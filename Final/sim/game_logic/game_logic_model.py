"""
Golden model for game_logic.vhd — mirrors the VHDL LFSR-based FSM cycle-for-cycle.
Run directly to regenerate game_logic_vectors.txt.

Testbench generics (must match game_logic_tb.vhd):
    CLK_FREQUENCY = 10
    TICK_LENGTH   = 2
    HOLE_SEED     = 0b101010  (42)
    TIME_SEED     = 0b1010101 (85)

VHDL constants (hardcoded in architecture):
    START_SECONDS  = 30
    MAX_ACTIVE     = 2
    HIT_TIME_BONUS = 1
    MIN_MOLE_TICKS = 3
"""

NUM_MOLES      = 6
MAX_ACTIVE     = 2
START_SECONDS  = 30
HIT_TIME_BONUS = 1
MIN_MOLE_TICKS = 3

CLK_FREQUENCY  = 10
TICK_LENGTH    = 2
HOLE_SEED      = 0b101010   # 6 bits
TIME_SEED      = 0b1010101  # 7 bits


def _step_lfsr6(v: int) -> int:
    """6-bit LFSR: hole_lfsr <= hole_lfsr(4:0) & (hole_lfsr(5) xor hole_lfsr(4))"""
    new_bit = ((v >> 5) ^ (v >> 4)) & 1
    return ((v << 1) & 0x3F) | new_bit


def _step_lfsr7(v: int) -> int:
    """7-bit LFSR: time_lfsr <= time_lfsr(5:0) & (time_lfsr(6) xor time_lfsr(5))"""
    new_bit = ((v >> 6) ^ (v >> 5)) & 1
    return ((v << 1) & 0x7F) | new_bit


class GameLogicModel:
    def __init__(self):
        self._reset_regs()

    def _reset_regs(self):
        self.cur_state      = 'IDLE'
        self.cur_score      = 0
        self.cur_mole_state = ['HIDDEN'] * NUM_MOLES
        self.cur_mole_time  = [0] * NUM_MOLES
        self.cur_time_left  = 0
        self.second_cnt     = 0
        self.tick_cnt       = 0
        self.hole_lfsr      = HOLE_SEED
        self.time_lfsr      = TIME_SEED

    def step(self, rst: int, hole_idx: int, strike: int):
        """Advances model by one rising clock edge. Returns output tuple."""
        if rst:
            self._reset_regs()
            return self._output()

        # --- Combinational FSM reads current registered values ---
        next_state      = self.cur_state
        next_score      = self.cur_score
        next_mole_state = list(self.cur_mole_state)
        next_mole_time  = list(self.cur_mole_time)
        next_time_left  = self.cur_time_left

        # count_active uses cur_mole_state (registered, same as VHDL combinational signal)
        moles_active = sum(1 for s in self.cur_mole_state if s == 'VISIBLE')

        if self.cur_state == 'IDLE':
            if strike:
                next_state     = 'PLAY'
                next_score     = 0
                next_time_left = START_SECONDS

        elif self.cur_state == 'PLAY':
            v_score = self.cur_score
            v_time  = self.cur_time_left

            if self.second_cnt == CLK_FREQUENCY - 1:
                # Second boundary: age moles, try to spawn, countdown
                for i in range(NUM_MOLES):
                    if self.cur_mole_state[i] == 'VISIBLE':
                        if self.cur_mole_time[i] <= 1:
                            next_mole_state[i] = 'HIDDEN'
                            next_mole_time[i]  = 0
                        else:
                            next_mole_time[i] = self.cur_mole_time[i] - 1

                # Spawn uses CURRENT lfsr (not yet advanced this cycle)
                hole = self.hole_lfsr % NUM_MOLES
                if moles_active < MAX_ACTIVE and self.cur_mole_state[hole] == 'HIDDEN':
                    next_mole_state[hole] = 'VISIBLE'
                    next_mole_time[hole]  = MIN_MOLE_TICKS + (self.time_lfsr & 0x7)

                if v_time > 0:
                    v_time -= 1

            elif self.tick_cnt == TICK_LENGTH - 1:
                # Tick boundary (not second): age moles only
                for i in range(NUM_MOLES):
                    if self.cur_mole_state[i] == 'VISIBLE':
                        if self.cur_mole_time[i] <= 1:
                            next_mole_state[i] = 'HIDDEN'
                            next_mole_time[i]  = 0
                        else:
                            next_mole_time[i] = self.cur_mole_time[i] - 1

            # Strike check always runs; uses cur_mole_state (hit wins over same-cycle expiry)
            if strike and hole_idx < NUM_MOLES:
                if self.cur_mole_state[hole_idx] == 'VISIBLE':
                    next_mole_state[hole_idx] = 'HIDDEN'
                    next_mole_time[hole_idx]  = 0
                    v_score = min(v_score + 1, 99)
                    v_time  = min(v_time + HIT_TIME_BONUS, 99)
                else:
                    v_score = max(v_score - 1, 0)

            next_score     = v_score
            next_time_left = v_time

            if v_time == 0:
                next_state      = 'GAME_OVER'
                next_mole_state = ['HIDDEN'] * NUM_MOLES
                next_mole_time  = [0] * NUM_MOLES

        elif self.cur_state == 'GAME_OVER':
            if strike:
                next_state = 'IDLE'

        # --- Counter updates (only run in PLAY) ---
        if self.cur_state == 'PLAY':
            next_tick_cnt   = 0 if self.tick_cnt   == TICK_LENGTH   - 1 else self.tick_cnt   + 1
            next_second_cnt = 0 if self.second_cnt == CLK_FREQUENCY - 1 else self.second_cnt + 1
        else:
            next_tick_cnt   = 0
            next_second_cnt = 0

        # --- Both LFSRs advance every clock regardless of state ---
        self.hole_lfsr = _step_lfsr6(self.hole_lfsr)
        self.time_lfsr = _step_lfsr7(self.time_lfsr)

        # --- Commit all registers ---
        self.cur_state      = next_state
        self.cur_score      = next_score
        self.cur_mole_state = next_mole_state
        self.cur_mole_time  = next_mole_time
        self.cur_time_left  = next_time_left
        self.tick_cnt       = next_tick_cnt
        self.second_cnt     = next_second_cnt

        return self._output()

    def _output(self):
        """Returns (game_state_int, [mole0..5], score_tens, score_ones, time_tens, time_ones)."""
        gs = {'IDLE': 0, 'PLAY': 1, 'GAME_OVER': 2}[self.cur_state]
        moles = [1 if s == 'VISIBLE' else 0 for s in self.cur_mole_state]
        return (gs, moles,
                self.cur_score // 10, self.cur_score % 10,
                self.cur_time_left // 10, self.cur_time_left % 10)


def generate_vectors(filename="game_logic_vectors.txt"):
    model = GameLogicModel()
    vectors = []

    def apply(rst, hole_idx, strike):
        gs, moles, st, so, tt, to_ = model.step(rst, hole_idx, strike)
        vectors.append((rst, hole_idx, strike, gs,
                        moles[0], moles[1], moles[2], moles[3], moles[4], moles[5],
                        st, so, tt, to_))

    def run(rst, hole_idx, strike, n):
        for _ in range(n):
            apply(rst, hole_idx, strike)

    # 1. Reset sequence
    run(1, 0, 0, 5)
    run(0, 0, 0, 5)

    # 2. Strike to start first game (cursor at hole 0)
    run(0, 0, 1, 1)
    run(0, 0, 0, 1)

    # 3. Play first game (30 s x 10 clk/s = 300 cycles)
    #    Mix of idle cycles and deliberate strikes at different holes
    cursor = 0
    for cycle in range(300):
        strike = 0
        # Attempt strikes at various points; model decides hit or miss
        if cycle in (8, 18, 28, 48, 68, 88, 118, 148, 178, 208, 238, 268):
            strike = 1
        # Shift cursor partway through
        if cycle == 30:
            cursor = 2
        elif cycle == 100:
            cursor = 4
        elif cycle == 200:
            cursor = 1
        apply(0, cursor, strike)

    # At this point state should be GAME_OVER (time ran out)

    # 4. Idle in GAME_OVER then restart
    run(0, 0, 0, 5)
    run(0, 0, 1, 1)   # strike → IDLE
    run(0, 0, 0, 3)

    # 5. Second game — start immediately, let time expire without input
    run(0, 0, 1, 1)   # → PLAY
    run(0, 0, 0, 1)
    run(0, 0, 0, 299) # 30 s - 1 cycle (time hits 0 on cycle 300)
    run(0, 0, 0, 2)   # confirm GAME_OVER

    # 6. Final restart to IDLE
    run(0, 0, 1, 1)
    run(0, 0, 0, 3)

    with open(filename, "w") as f:
        for row in vectors:
            f.write(" ".join(str(x) for x in row) + "\n")

    print(f"Generated {len(vectors)} test vectors in {filename}")


if __name__ == "__main__":
    generate_vectors()
