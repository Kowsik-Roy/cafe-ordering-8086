# Assembly Café

A console ordering and billing program written in 16-bit Intel 8086 assembly for CSE341. Choose from eight menu items, enter quantities, rate each order line and leave optional feedback. Prices are in Bangladeshi taka (Tk).

## Example order

Two coffees at Tk 35 each and one sandwich at Tk 50 give a subtotal of Tk 120. With a 15% tip, the program displays the following amounts.

```text
Subtotal: Tk 120
Tip: Tk 18.00
Total due: Tk 138.00
```

## Run the program

Open `cafe.asm` in EMU8086, assemble it and start the emulator. Use the console to enter each choice as prompted.

| Prompt | Input |
| --- | --- |
| Menu item and quantity | Press one key for the item (1–8), then one key for the quantity (1–9). |
| Add another item | Press Y or N. Billing starts automatically after 20 lines. |
| Ratings | Press Y to rate each line from 1 to 5, or N to skip. |
| Feedback | Press Y, type up to 200 characters and press Enter, or press N to skip. |
| Tip | Press Y, type a whole percentage from 1 to 50 and press Enter, or press N to skip. |
| Another order | Press Y to start over or N to exit. |

Use Enter only after feedback text or the numeric percentage. Both lowercase and uppercase Y/N work. For the example order, press `1`, `2`, `y`, `2`, `1`, `n`, `n`, `n`, `y`, then type `15` and press Enter. Press `n` to exit.

## Implementation

- Three parallel byte arrays hold menu IDs, quantities and ratings. Repeating a menu item creates a separate line. Each order lives in memory for the current transaction.
- The billing loop looks up each price by menu ID. At the current prices, the largest subtotal is 20 × 9 × Tk 50 = Tk 9,000.
- A 16-bit multiply stores the full tip product in DX:AX. Division by 100 yields whole taka in AX and paisa in DX. This keeps fractional tips exact, including a 1% tip of Tk 0.35 on one coffee.
- DOS interrupt 21h handles keyboard input and console output. The feedback loop uses the returned length so a literal dollar sign prints correctly.

## Automated tests

On x86-64 Linux with Python 3 and GNU binutils (`as` and `ld`), run these commands from the project directory.

```sh
python3 -m venv .venv
. .venv/bin/activate
python3 -m pip install -r tests/requirements.txt
python3 -m unittest discover -s tests -v
```

The nine tests run 631 scripted sessions, including all 72 item/quantity pairs, all 50 tip rates, 500 seeded random orders, invalid inputs, maximum capacity, feedback boundaries and a second order in the same session.

The test adapter translates this file's MASM-style syntax to GNU assembler syntax and runs the resulting 16-bit instructions in Unicorn. It simulates the DOS console services used here. The tests cover application logic. EMU8086 compilation, keyboard editing and screen rendering still need a separate check in the target emulator.
