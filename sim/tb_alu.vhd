-- GreenGemCPU - Testbench ALU
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity tb_alu is
end entity tb_alu;

architecture sim of tb_alu is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '1';
    signal a, b   : std_logic_vector(31 downto 0) := (others => '0');
    signal op     : std_logic_vector(4 downto 0) := (others => '0');
    signal result : std_logic_vector(31 downto 0);
    signal hi, lo : std_logic_vector(31 downto 0);
    signal done   : boolean := false;
begin

    clk <= not clk after 5 ns when not done else '0';

    dut: entity work.alu
        port map (clk => clk, rst => rst, a => a, b => b, op => op,
                  result => result, hi => hi, lo => lo);

    process
        variable errors : natural := 0;
        procedure chk(exp : std_logic_vector(31 downto 0); name : string;
                      errors : inout natural) is
        begin
            if result /= exp then
                report "FAIL " & name & ": got 0x" & to_hstring(result) &
                       " expected 0x" & to_hstring(exp) severity error;
                errors := errors + 1;
            end if;
        end procedure;
    begin
        rst <= '1'; wait for 20 ns; rst <= '0';
        wait until rising_edge(clk);

        a <= x"0000000a"; b <= x"00000003";
        op <= ALU_ADD;  wait until rising_edge(clk); wait for 1 ns; chk(x"0000000d", "add", errors);
        op <= ALU_SUB;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000007", "sub", errors);
        op <= ALU_AND;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000002", "and", errors);
        op <= ALU_OR;   wait until rising_edge(clk); wait for 1 ns; chk(x"0000000b", "or", errors);
        op <= ALU_XOR;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000009", "xor", errors);
        op <= ALU_NOR;  wait until rising_edge(clk); wait for 1 ns; chk(x"fffffff4", "nor", errors);
        a <= x"00000003"; b <= x"0000000a";
        op <= ALU_SLT;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000001", "slt", errors);
        a <= x"ffffffff"; b <= x"00000001";
        op <= ALU_SLT;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000001", "slt neg", errors);
        op <= ALU_SLTU; wait until rising_edge(clk); wait for 1 ns; chk(x"00000000", "sltu", errors);
        a <= x"00000003"; b <= x"0000000a";
        a <= x"00000001"; b <= x"00000004";
        op <= ALU_SLL;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000010", "sll", errors);
        op <= ALU_SRL;  wait until rising_edge(clk); wait for 1 ns; chk(x"00000000", "srl", errors);
        a <= x"80000000";
        op <= ALU_SRA;  wait until rising_edge(clk); wait for 1 ns; chk(x"f8000000", "sra", errors);
        op <= ALU_LUI;  b <= x"0000abcd"; wait until rising_edge(clk); wait for 1 ns; chk(x"abcd0000", "lui", errors);

        -- MULT/DIV: HI/LO werden am Takt uebernommen
        a <= x"00000006"; b <= x"00000007"; op <= ALU_MULT;
        wait until rising_edge(clk); wait for 1 ns;
        op <= ALU_MFLO; wait until rising_edge(clk); wait for 1 ns; chk(x"0000002a", "mult lo", errors);
        op <= ALU_MFHI; wait until rising_edge(clk); wait for 1 ns; chk(x"00000000", "mult hi", errors);
        a <= x"ffffff9c"; b <= x"00000007"; op <= ALU_DIV; -- -100 / 7
        wait until rising_edge(clk); wait for 1 ns;
        op <= ALU_MFLO; wait until rising_edge(clk); wait for 1 ns; chk(x"fffffff2", "div lo (-14)", errors);
        op <= ALU_MFHI; wait until rising_edge(clk); wait for 1 ns; chk(x"fffffffe", "div hi (-2)", errors);

        if errors = 0 then
            report "TB_ALU: ALLE TESTS BESTANDEN" severity note;
        else
            report "TB_ALU: FEHLER" severity error;
        end if;
        assert errors = 0 report "TB_ALU FAILED" severity failure;
        done <= true;
        std.env.stop;
    end process;

end architecture sim;
