import random

# Configuration matching testbench generics
DEBOUNCE_TICKS = 8
NUM_HOLES = 6  # Adjust to match mole_state_array_t'length in whac_pkg
MAX_HOLE = NUM_HOLES - 1


class ButtonInputModel:
    def __init__(self, debounce_ticks: int, max_hole: int):
        self.debounce_ticks = debounce_ticks
        self.max_hole = max_hole
        self.reset()

    def reset(self):
        # Active-low idle state is 1
        self.key_s1 = [1, 1, 1, 1]
        self.key_s2 = [1, 1, 1, 1]
        self.key_clean = [1, 1, 1, 1]
        self.key_prev = [1, 1, 1, 1]
        self.cnt = [0, 0, 0, 0]
        self.hole_idx = 0
        self.strike = 0

    def step(self, rst: int, key: list[int]) -> tuple[int, int]:
        """Advances model by one rising clock edge. `key` is [key0, key1, key2, key3]."""
        if rst == 1:
            self.reset()
            return self.hole_idx, self.strike

        # Snapshot current registers before non-blocking assignments resolve
        next_s1 = list(key)
        next_s2 = list(self.key_s1)
        next_clean = list(self.key_clean)
        next_cnt = list(self.cnt)
        next_prev = list(self.key_clean)

        # Debounce logic evaluates current key_s2 and key_clean
        for i in range(4):
            if self.key_s2[i] != self.key_clean[i]:
                if self.cnt[i] == self.debounce_ticks - 1:
                    next_clean[i] = self.key_s2[i]
                    next_cnt[i] = 0
                else:
                    next_cnt[i] = self.cnt[i] + 1
            else:
                next_cnt[i] = 0

        # Falling edge evaluates current key_prev and key_clean
        fall_edge = [
            1 if (self.key_prev[i] == 1 and self.key_clean[i] == 0) else 0
            for i in range(4)
        ]

        # Left (KEY3) / Right (KEY2) movement
        next_hole = self.hole_idx
        if fall_edge[3] == 1 and fall_edge[2] == 0:
            next_hole = self.max_hole if self.hole_idx == 0 else self.hole_idx - 1
        elif fall_edge[2] == 1 and fall_edge[3] == 0:
            next_hole = 0 if self.hole_idx == self.max_hole else self.hole_idx + 1

        # Strike (KEY0)
        next_strike = fall_edge[0]

        # Commit register updates
        self.key_s1 = next_s1
        self.key_s2 = next_s2
        self.key_clean = next_clean
        self.cnt = next_cnt
        self.key_prev = next_prev
        self.hole_idx = next_hole
        self.strike = next_strike

        return self.hole_idx, self.strike


def generate_vectors(filename="button_input_vectors.txt"):
    model = ButtonInputModel(DEBOUNCE_TICKS, MAX_HOLE)
    vectors = []  # (rst, key_bits_str, exp_hole_idx, exp_strike)

    def apply_cycles(rst: int, key_val: int, cycles: int):
        # Convert 4-bit integer to [bit0, bit1, bit2, bit3]
        key_bits = [(key_val >> i) & 1 for i in range(4)]
        key_str = f"{key_val:04b}"
        for _ in range(cycles):
            exp_hole, exp_strike = model.step(rst, key_bits)
            vectors.append((rst, key_str, exp_hole, exp_strike))

    # 1. Reset sequence (Idle key = "1111")
    apply_cycles(rst=1, key_val=0b1111, cycles=5)
    apply_cycles(rst=0, key_val=0b1111, cycles=5)

    # 2. Glitch / Contact bounce test on KEY2 (Right) - shorter than DEBOUNCE_TICKS
    for _ in range(4):
        apply_cycles(rst=0, key_val=0b1011, cycles=DEBOUNCE_TICKS - 2)
        apply_cycles(rst=0, key_val=0b1111, cycles=2)

    # 3. Valid Right presses (KEY2 = 0) with bounce before settling, testing wrap-around
    for _ in range(NUM_HOLES + 2):
        apply_cycles(rst=0, key_val=0b1011, cycles=3)
        apply_cycles(rst=0, key_val=0b1111, cycles=2)
        apply_cycles(rst=0, key_val=0b1011, cycles=DEBOUNCE_TICKS + 5)
        apply_cycles(rst=0, key_val=0b1111, cycles=DEBOUNCE_TICKS + 5)

    # 4. Valid Left presses (KEY3 = 0), testing wrap-around below 0
    for _ in range(NUM_HOLES + 2):
        apply_cycles(rst=0, key_val=0b0111, cycles=DEBOUNCE_TICKS + 5)
        apply_cycles(rst=0, key_val=0b1111, cycles=DEBOUNCE_TICKS + 5)

    # 5. Simultaneous Left + Right press (KEY3=0 and KEY2=0 -> "0011") - should NOT move
    apply_cycles(rst=0, key_val=0b0011, cycles=DEBOUNCE_TICKS + 5)
    apply_cycles(rst=0, key_val=0b1111, cycles=DEBOUNCE_TICKS + 5)

    # 6. Strike button (KEY0 = 0 -> "1110") - verify single-cycle pulse even when held
    apply_cycles(rst=0, key_val=0b1110, cycles=DEBOUNCE_TICKS + 10)
    apply_cycles(rst=0, key_val=0b1111, cycles=DEBOUNCE_TICKS + 5)

    # 7. Randomized stress test
    random.seed(42)
    for _ in range(200):
        rand_key = random.randint(0, 15)
        hold_len = random.choice([1, 2, DEBOUNCE_TICKS - 1, DEBOUNCE_TICKS + 3])
        apply_cycles(rst=0, key_val=rand_key, cycles=hold_len)

    # 8. Mid-operation reset
    apply_cycles(rst=1, key_val=0b1111, cycles=3)
    apply_cycles(rst=0, key_val=0b1111, cycles=5)

    with open(filename, "w") as f:
        for rst, key_str, exp_hole, exp_strike in vectors:
            f.write(f"{rst} {key_str} {exp_hole} {exp_strike}\n")

    print(f"Generated {len(vectors)} test vectors in {filename}")


if __name__ == "__main__":
    generate_vectors()