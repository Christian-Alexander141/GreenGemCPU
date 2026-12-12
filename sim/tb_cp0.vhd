-- GreenGemCPU - dedizierte Testbench fuer die CP0-Einheit
-- Testet: Reset, mtc0/mfc0, irq_take, eret, Prioritaet irq_take > mtc0,
--         eret loescht nur EXL (nicht IP0), IP0 per mtc0 quittierbar.
-- Start: ghdl -r tb_cp0 --stop-time=1us

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity tb_cp0 is
end entity tb_cp0;

architecture sim of tb_cp0 is
    signal clk        : std_logic := '0';
    signal rst        : std_logic := '1';
    signal rd_index   : std_logic_vector(4 downto 0) := (others => '0');
    signal rd_data    : std_logic_vector(31 downto 0);
    signal we_mtc0    : std_logic := '0';
    signal mtc0_index : std_logic_vector(4 downto 0) := (others => '0');
    signal mtc0_data  : std_logic_vector(31 downto 0) := (others => '0');
    signal irq_take   : std_logic := '0';
    signal epc_in     : std_logic_vector(31 downto 0) := (others => '0');
    signal eret       : std_logic := '0';
    signal status     : std_logic_vector(31 downto 0);
    signal cause      : std_logic_vector(31 downto 0);
    signal epc        : std_logic_vector(31 downto 0);

    signal done : boolean := false;
begin

    clk <= not clk after 5 ns when not done else '0';

    dut: entity work.cp0
        port map (clk, rst, rd_index, rd_data, we_mtc0, mtc0_index, mtc0_data,
                  irq_take, epc_in, eret, status, cause, epc);

    stim: process
        variable errors : natural := 0;

        procedure chk_sig(sig : std_logic_vector(31 downto 0);
                          exp : std_logic_vector(31 downto 0);
                          name : string) is
        begin
            if sig /= exp then
                report "FAIL " & name & ": got 0x" & to_hstring(sig) &
                       " expected 0x" & to_hstring(exp) severity error;
                errors := errors + 1;
            else
                report "PASS " & name severity note;
            end if;
        end procedure;

        procedure chk_bit(sig : std_logic_vector(31 downto 0); bit : integer;
                          exp : std_logic; name : string) is
        begin
            if sig(bit) /= exp then
                report "FAIL " & name & ": bit " & integer'image(bit) &
                       " = " & std_logic'image(sig(bit)) &
                       " expected " & std_logic'image(exp) severity error;
                errors := errors + 1;
            else
                report "PASS " & name severity note;
            end if;
        end procedure;
    begin
        -- 1) Reset: alle Register = 0
        rst <= '1';
        wait for 15 ns;
        rst <= '0';
        wait for 10 ns;
        chk_sig(status, x"00000000", "reset status=0");
        chk_sig(cause,  x"00000000", "reset cause=0");
        chk_sig(epc,    x"00000000", "reset epc=0");

        -- 2) mtc0 Status: IE=1 setzen (bit0)
        we_mtc0    <= '1';
        mtc0_index <= CP0_STATUS;
        mtc0_data  <= x"00000001";
        wait until rising_edge(clk);
        wait for 1 ns;
        we_mtc0    <= '0';
        wait for 10 ns;
        chk_bit(status, STATUS_IE, '1', "mtc0 status IE=1");
        chk_bit(status, STATUS_EXL, '0', "mtc0 status EXL=0");

        -- 3) mfc0 (kombinatorisch lesen): rd_index=Status
        rd_index <= CP0_STATUS;
        wait for 1 ns;
        chk_sig(rd_data, x"00000001", "mfc0 status");

        -- 4) mtc0 EPC
        rd_index   <= CP0_EPC;
        we_mtc0    <= '1';
        mtc0_index <= CP0_EPC;
        mtc0_data  <= x"DEADBEEF";
        wait until rising_edge(clk);
        wait for 1 ns;
        we_mtc0    <= '0';
        wait for 10 ns;
        chk_sig(epc, x"DEADBEEF", "mtc0 epc");
        chk_sig(rd_data, x"DEADBEEF", "mfc0 epc");

        -- 5) irq_take: EPC=epc_in, IP0=1, EXL=1
        irq_take <= '1';
        epc_in   <= x"00000040";
        wait until rising_edge(clk);
        wait for 1 ns;
        irq_take <= '0';
        wait for 10 ns;
        chk_sig(epc, x"00000040", "irq_take epc");
        chk_bit(cause, CAUSE_IP0, '1', "irq_take IP0=1");
        chk_bit(status, STATUS_EXL, '1', "irq_take EXL=1");
        chk_bit(status, STATUS_IE, '1', "irq_take IE unchanged");

        -- 6) eret: EXL=0, IP0 bleibt 1 (Bugfix: eret darf IP0 nicht loeschen)
        eret <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        eret <= '0';
        wait for 10 ns;
        chk_bit(status, STATUS_EXL, '0', "eret EXL=0");
        chk_bit(cause, CAUSE_IP0, '1', "eret IP0 stays 1");

        -- 7) IP0 per mtc0 Cause quittieren
        rd_index   <= CP0_CAUSE;
        we_mtc0    <= '1';
        mtc0_index <= CP0_CAUSE;
        mtc0_data  <= x"00000000";
        wait until rising_edge(clk);
        wait for 1 ns;
        we_mtc0    <= '0';
        wait for 10 ns;
        chk_bit(cause, CAUSE_IP0, '0', "mtc0 cause clears IP0");
        chk_sig(rd_data, x"00000000", "mfc0 cause=0");

        -- 8) Prioritaet: mtc0 + irq_take gleichzeitig -> irq_take gewinnt
        we_mtc0    <= '1';
        mtc0_index <= CP0_STATUS;
        mtc0_data  <= x"00000000";   -- will clear IE and EXL
        irq_take   <= '1';
        epc_in     <= x"00000080";
        wait until rising_edge(clk);
        wait for 1 ns;
        we_mtc0    <= '0';
        irq_take   <= '0';
        wait for 10 ns;
        chk_bit(status, STATUS_EXL, '1', "priority: irq_take EXL wins over mtc0");
        chk_sig(epc, x"00000080", "priority: irq_take epc wins over mtc0");
        chk_bit(cause, CAUSE_IP0, '1', "priority: irq_take IP0=1");

        -- 9) Unbekannter Index liest 0
        rd_index <= "11111";
        wait for 1 ns;
        chk_sig(rd_data, x"00000000", "unknown rd_index = 0");

        -- Ergebnis
        wait for 20 ns;
        if errors = 0 then
            report "TB_CP0: ALLE TESTS BESTANDEN" severity note;
        else
            report "TB_CP0: " & integer'image(errors) & " FEHLER" severity error;
        end if;
        assert errors = 0 report "TB_CP0 FAILED" severity failure;
        done <= true;
        wait;
    end process stim;

end architecture sim;
