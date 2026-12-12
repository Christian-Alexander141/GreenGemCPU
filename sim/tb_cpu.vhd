-- GreenGemCPU - Testbench CPU-Kern (mips_cpu) mit lokalen Speichermodellen.
-- Laedt sw/test_cpu.s (assembliert nach test_cpu.mem), pulsed irq und prueft
-- die Ergebnisworte im Datenmodell (0x100..0x1a4).
-- Start im sim/-Verzeichnis:  ghdl -r tb_cpu --stop-time=200us

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_cpu is
end entity tb_cpu;

architecture sim of tb_cpu is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal irq : std_logic := '0';

    signal imem_addr    : std_logic_vector(31 downto 0);
    signal imem_rd      : std_logic_vector(31 downto 0);
    signal dmem_addr    : std_logic_vector(31 downto 0);
    signal dmem_re      : std_logic;
    signal dmem_rd      : std_logic_vector(31 downto 0);
    signal dmem_wr_addr : std_logic_vector(31 downto 0);
    signal dmem_we      : std_logic;
    signal dmem_be      : std_logic_vector(3 downto 0);
    signal dmem_wr_data : std_logic_vector(31 downto 0);
    signal pc_debug     : std_logic_vector(31 downto 0);

    signal done : boolean := false;

    type mem_t is array (0 to 4095) of std_logic_vector(31 downto 0);
    signal imem : mem_t := (others => (others => '0'));
    signal dmem : mem_t := (others => (others => '0'));
begin

    clk <= not clk after 5 ns when not done else '0';

    dut: entity work.mips_cpu
        port map (clk, rst, irq, imem_addr, imem_rd,
                  dmem_addr, dmem_re, dmem_rd, dmem_wr_addr, dmem_we, dmem_be,
                  dmem_wr_data, pc_debug,
                  open, open, open, open);

    -- Instruktionsmodell: Datei laden + synchroner Leseport
    load_proc: process
        file f : text;
        variable l : line;
        variable v : std_logic_vector(31 downto 0);
        variable idx : natural := 0;
    begin
        file_open(f, "test_cpu.mem", read_mode);
        while not endfile(f) and idx < 4096 loop
            readline(f, l);
            if l'length > 0 then
                hread(l, v);
                imem(idx) <= v;
                idx := idx + 1;
            end if;
        end loop;
        file_close(f);
        wait;
    end process load_proc;

    imem_proc: process (clk)
    begin
        if rising_edge(clk) then
            imem_rd <= imem(to_integer(unsigned(imem_addr(31 downto 2))) mod 4096);
        end if;
    end process imem_proc;

    -- Datenmodell: dual-port wie data_mem
    dmem_proc: process (clk)
        variable idx : natural;
    begin
        if rising_edge(clk) then
            dmem_rd <= dmem(to_integer(unsigned(dmem_addr(31 downto 2))) mod 4096);
            if dmem_we = '1' then
                idx := to_integer(unsigned(dmem_wr_addr(31 downto 2))) mod 4096;
                for i in 0 to 3 loop
                    if dmem_be(i) = '1' then
                        dmem(idx)((8*i+7) downto (8*i)) <= dmem_wr_data((8*i+7) downto (8*i));
                    end if;
                end loop;
            end if;
        end if;
    end process dmem_proc;

    -- tohost-Handler + Checks
    check_proc: process (clk)
        variable errors : natural := 0;

        procedure chk(addr : natural; exp : std_logic_vector(31 downto 0); name : string) is
        begin
            if dmem(addr / 4) /= exp then
                report "FAIL " & name & " @0x" & to_hstring(dmem(addr/4)) &
                       " erwartet 0x" & to_hstring(exp) severity error;
                errors := errors + 1;
            end if;
        end procedure;
    begin
        if rising_edge(clk) then
            if dmem_we = '1' and dmem_wr_addr = x"20000000" and not done then
                done <= true;
                report "tohost empfangen, pruefe Ergebnisse..." severity note;
                chk(16#100#, x"0000000c", "add");
                chk(16#104#, x"00000002", "sub");
                chk(16#108#, x"00000005", "and");
                chk(16#10c#, x"00000007", "or");
                chk(16#110#, x"00000002", "xor");
                chk(16#114#, x"fffffffA", "nor");
                chk(16#118#, x"00000001", "slt");
                chk(16#11c#, x"00000000", "sltu");
                chk(16#120#, x"0000000d", "load-use");
                chk(16#128#, x"00000037", "store-load");
                chk(16#12c#, x"12345678", "lui/ori");
                chk(16#130#, x"00005600", "andi");
                chk(16#134#, x"00000010", "sll");
                chk(16#138#, x"00000004", "srl");
                chk(16#13c#, x"fffffffc", "sra");
                chk(16#140#, x"00000010", "sllv");
                chk(16#144#, x"00000001", "srlv");
                chk(16#148#, x"fffffffc", "srav");
                chk(16#14c#, x"0000002a", "mult lo");
                chk(16#150#, x"00000000", "mult hi");
                chk(16#154#, x"0000000e", "div lo");
                chk(16#158#, x"00000002", "div hi");
                chk(16#15c#, x"00000001", "multu lo");
                chk(16#160#, x"fffffffe", "multu hi");
                chk(16#164#, x"00000001", "branch1");
                chk(16#168#, x"00000002", "branch2");
                chk(16#16c#, x"00000003", "branch3");
                chk(16#170#, x"0000004d", "jal/jr");
                chk(16#184#, x"ffffff80", "lb");
                chk(16#188#, x"00000080", "lbu");
                chk(16#190#, x"ffff8001", "lh");
                chk(16#194#, x"00008001", "lhu");
                chk(16#1a0#, x"00000001", "irq_cnt");
                chk(16#200#, x"00000001", "irq_cnt@0x200");
                if dmem(16#204# / 4)(1 downto 0) /= "00" then
                    report "FAIL epc nicht wort-aligned" severity error;
                    errors := errors + 1;
                end if;
                if errors = 0 then
                    report "TB_CPU: ALLE TESTS BESTANDEN" severity note;
                else
                    report "TB_CPU: " & integer'image(errors) & " FEHLER" severity error;
                end if;
                assert errors = 0 report "TB_CPU FAILED" severity failure;
                std.env.stop;
            end if;
        end if;
    end process check_proc;

    -- Reset + IRQ-Puls
    stim_proc: process
    begin
        rst <= '1';
        wait for 25 ns;
        rst <= '0';
        -- IRQ pulsen, sobald das Programm in wait1 haengt (ab ~4 us sicher)
        wait until rising_edge(clk);
        wait for 4 us;
        irq <= '1';
        wait for 20 ns;
        irq <= '0';
        -- Timeout
        wait for 200 us;
        report "TB_CPU: TIMEOUT (kein tohost)" severity failure;
        std.env.stop;
    end process stim_proc;

end architecture sim;
