"""Exercise the assembly program from startup to DOS exit with scripted keys."""
import random
import re
import unittest
from pathlib import Path

from emulator import assemble, run

PROGRAM = assemble(Path(__file__).resolve().parents[1] / "cafe.asm")
PRICES = [35, 50, 40, 20, 35, 45, 30, 25]


def money(paisa):
    return f"{paisa // 100}.{paisa % 100:02d}"


class CafeTests(unittest.TestCase):
    def test_menu_and_quantities(self):
        for item, price in enumerate(PRICES, 1):
            for qty in range(1, 10):
                with self.subTest(item=item, qty=qty):
                    out = run(PROGRAM, f"{item}{qty}nnnnn")
                    self.assertRegex(out, rf"(?m)^{item}\. .+Tk {price}$")
                    self.assertIn(f"Subtotal: Tk {price * qty}\n", out)
                    self.assertIn(f"Total due: Tk {price * qty}.00\n", out)
                    self.assertNotIn("Invalid input", out)

    def test_percentages(self):
        for percent in range(1, 51):
            with self.subTest(percent=percent):
                # Tk 35 exposes fractional amounts and leading zeros.
                out = run(PROGRAM, f"11nnny{percent}\rn")
                self.assertIn(f"Tip: Tk {money(35 * percent)}\n", out)
                self.assertIn(f"Total due: Tk {money(3500 + 35 * percent)}\n", out)

    def test_random_orders(self):
        rng = random.Random(341)
        for case in range(500):
            count = rng.randint(1, 20)
            order = [(rng.randint(1, 8), rng.randint(1, 9)) for _ in range(count)]
            subtotal = sum(PRICES[item - 1] * qty for item, qty in order)
            percent = rng.randint(0, 50)
            keys = "y".join(f"{item}{qty}" for item, qty in order)
            if count < 20:
                keys += "n"
            keys += "nn" + (f"y{percent}\r" if percent else "n") + "n"
            with self.subTest(case=case, order=order, percent=percent):
                out = run(PROGRAM, keys)
                self.assertIn(f"Subtotal: Tk {subtotal}\n", out)
                self.assertIn(f"Total due: Tk {money(subtotal * (100 + percent))}\n", out)
                self.assertNotIn("Invalid input", out)

    def test_mixed_order(self):
        out = run(PROGRAM, "12Y21NY54YGreat $5 deal\rY15\rN")
        self.assertIn("Subtotal: Tk 120\n", out)
        self.assertIn("\n1:5\n2:4\n", out)
        self.assertIn("It was: Great $5 deal\n", out)
        self.assertIn("Tip: Tk 18.00\nTotal due: Tk 138.00\n", out)

    def test_invalid_keys(self):
        out = run(PROGRAM, "09a40x2!N?Y065?N?N?N")
        self.assertEqual(out.count("Invalid input"), 12)
        self.assertIn("\n4:5\n", out)
        self.assertIn("Total due: Tk 40.00\n", out)

    def test_invalid_percentages(self):
        bad = ["", "0", "00", "51", "99", "-5", "a", "3x", "100", "1234"]
        keys = "22nnny" + "".join(entry + "\r" for entry in bad) + "5\rn"
        out = run(PROGRAM, keys)
        self.assertEqual(out.count("Invalid input"), len(bad))
        self.assertIn("Tip: Tk 5.00\nTotal due: Tk 105.00\n", out)

    def test_capacity_and_wide_product(self):
        out = run(PROGRAM, "29y" * 19 + "29y" + "5" * 20 + "ny50\rn")
        self.assertEqual(out.count("Add another item?"), 19)
        self.assertEqual(out.count("Order limit reached"), 1)
        self.assertEqual(out.count("2:5\n"), 20)
        self.assertIn("Subtotal: Tk 9000\n", out)
        self.assertIn("Tip: Tk 4500.00\nTotal due: Tk 13500.00\n", out)

    def test_feedback(self):
        for feedback in ["", "$", "x" * 199 + "$", "a" * 201]:
            with self.subTest(length=len(feedback)):
                out = run(PROGRAM, f"31nny{feedback}\rnn")
                self.assertIn(f"It was: {feedback[:200]}\n", out)

    def test_new_order_clears_state(self):
        out = run(PROGRAM, "11y41ny23yFirst\ry5\ry81ny4yNext\rnn")
        self.assertEqual(re.findall(r"Total due: Tk (.+)", out), ["57.75", "25.00"])
        second = out.split("Welcome to the Assembly Cafe!")[-1]
        self.assertIn("\n8:4\n", second)
        self.assertIn("It was: Next\n", second)
        self.assertNotIn("First", second)
        self.assertNotIn("Tip: Tk", second)


if __name__ == "__main__":
    unittest.main()
