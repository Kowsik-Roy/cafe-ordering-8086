"""Run this project's 8086 instructions under Unicorn with scripted DOS console I/O.

The adapter handles only the MASM syntax used in this project. GNU as assembles
the instructions in 8086 mode. DOS program loading and console services are
simulated here. This is not an EMU8086 compiler or an interactive DOS console.
"""
import re
import subprocess
import tempfile
from pathlib import Path

from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR
from unicorn.x86_const import (
    UC_X86_REG_AX, UC_X86_REG_CS, UC_X86_REG_DS, UC_X86_REG_DX,
    UC_X86_REG_SP, UC_X86_REG_SS,
)

CODE, DATA, STACK = 0x1000, 0x2000, 0x3000


def data_bytes(args):
    """Convert DB literals and DUP storage into bytes."""
    values = bytearray()
    for token in re.findall(r"\d+\s+DUP\([^)]+\)|'[^']*'|[^,']+", args):
        token = token.strip()
        if not token:
            continue
        repeat = re.fullmatch(r"(\d+)\s+DUP\((.+)\)", token, re.I)
        if repeat:
            values.extend(data_bytes(repeat[2]) * int(repeat[1]))
        elif token.startswith("'"):
            values.extend(token[1:-1].encode("ascii"))
        else:
            values.append(0 if token == "?" else int(token))
    return values


def assemble(source):
    lines = [".intel_syntax noprefix", ".code16", ".arch i8086", ".text"]
    data = bytearray()
    symbols = {}
    widths = {}
    constants = {}
    in_code = False
    for raw in Path(source).read_text(encoding="ascii").splitlines():
        line = raw.partition(";")[0].strip()
        if not line:
            continue
        if line.upper() == ".CODE":
            in_code = True
            continue
        if not in_code:
            if line.startswith("."):
                continue
            name, kind, args = line.split(maxsplit=2)
            name = name.lower()
            symbols[name] = len(data)
            if kind.upper() == "DB":
                widths[name] = "byte"
                for key, value in constants.items():
                    if args.startswith(key + " "):
                        args = args.replace(key, value, 1)
                data.extend(data_bytes(args))
            elif kind.upper() == "DW":
                widths[name] = "word"
                data.extend((0 if args == "?" else int(args)).to_bytes(2, "little"))
            elif kind.upper() == "EQU":
                constants[name.upper()] = args
                symbols.pop(name)
                lines.append(f".equ {name}, {int(args)}")
            else:
                raise ValueError(line)
            continue

        if re.fullmatch(r"\w+ ENDP|END MAIN", line, re.I):
            continue
        if re.fullmatch(r"\w+ PROC", line, re.I):
            line = line.split()[0] + ":"
        line = re.sub(r"'(.)'", lambda m: str(ord(m[1])), line).lower()
        line = re.sub(r"\b([0-9][a-f0-9]*)h\b", r"0x\1", line)
        line = line.replace("@data", str(DATA))

        def operand(match):
            name, index = match.groups()
            if name not in symbols:
                return match[0]
            address = str(symbols[name]) + ("+" + index if index else "")
            prefix = "" if line.startswith("lea ") else widths[name] + " ptr "
            return f"{prefix}[{address}]"

        lines.append(re.sub(r"\b(\w+)(?:\[(\w+)\])?", operand, line))

    with tempfile.TemporaryDirectory() as directory:
        obj = Path(directory) / "cafe.o"
        binary = Path(directory) / "cafe.bin"
        subprocess.run(["as", "--32", "-o", obj], input="\n".join(lines) + "\n",
                       text=True, check=True)
        subprocess.run(["ld", "-m", "elf_i386", "-Ttext=0", "-e", "0",
                        "--oformat=binary", "-o", binary, obj], check=True)
        return binary.read_bytes(), bytes(data)


def run(program, keys):
    """Return a DOS console transcript. CR ends buffered input."""
    code, data = program
    cpu = Uc(UC_ARCH_X86, UC_MODE_16)
    cpu.mem_map(CODE << 4, 0x21000)
    cpu.mem_write(CODE << 4, code)
    cpu.mem_write(DATA << 4, data)
    cpu.reg_write(UC_X86_REG_CS, CODE)
    cpu.reg_write(UC_X86_REG_SS, STACK)
    cpu.reg_write(UC_X86_REG_SP, 0x100)
    output = bytearray()
    pending = bytearray(keys.encode("ascii"))
    done = False

    def interrupt(machine, number, _):
        nonlocal done
        ax = machine.reg_read(UC_X86_REG_AX)
        dx = machine.reg_read(UC_X86_REG_DX)
        address = (machine.reg_read(UC_X86_REG_DS) << 4) + dx
        action = ax >> 8
        if number != 0x21:
            raise RuntimeError(f"Unexpected interrupt {number:#x}")
        if action == 1:
            if not pending:
                raise ValueError(f"Missing key after {output[-100:]!r}")
            key = pending.pop(0)
            output.append(key)
            machine.reg_write(UC_X86_REG_AX, 0x100 | key)
        elif action == 2:
            output.append(dx & 255)
            machine.reg_write(UC_X86_REG_AX, 0x200 | (dx & 255))
        elif action == 9:
            text = machine.mem_read(address, 65536 - dx)
            output.extend(text[:text.index(b"$")])
            machine.reg_write(UC_X86_REG_AX, 0x924)
        elif action == 0x0a:
            capacity = machine.mem_read(address, 1)[0] - 1
            end = pending.index(13)
            line = bytes(pending[:min(end, capacity)])
            del pending[:end + 1]
            machine.mem_write(address + 1, bytes([len(line)]) + line + b"\r")
            output.extend(line + b"\r")
        elif ax == 0x4c00:
            done = True
            machine.emu_stop()
        else:
            raise RuntimeError(f"Unsupported INT 21h service {action:#x}")

    cpu.hook_add(UC_HOOK_INTR, interrupt)
    cpu.emu_start(CODE << 4, (CODE << 4) + len(code), count=250000)
    if not done or pending or cpu.reg_read(UC_X86_REG_SP) != 0x100:
        raise AssertionError(f"Bad exit or unused input {pending!r}: {output[-120:]!r}")
    return output.decode("ascii").replace("\r", "")
