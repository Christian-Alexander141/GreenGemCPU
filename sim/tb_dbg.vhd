library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_dbg is
end entity tb_dbg;

architecture sim of tb_dbg is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal irq : std_logic := '0';
    signal imem_addr, imem_rd : std_logic_vector(31 downto 0);
    signal dmem_addr : std_logic_vector(31 downto 0);
    signal dmem_re : std_logic;
    signal dmem_rd : std_logic_vector(31 downto 0);
    signal dmem_wr_addr : std_logic_vector(31 downto 0);
    signal dmem_we : std_logic;
    signal dmem_be : std_logic_vector(3 downto 0);
    signal dmem_wr_data : std_logic_vector(31 downto 0);
    signal pc_debug : std_logic_vector(31 downto 0);
    signal dbg_if_id_instr : std_logic_vector(31 downto 0);
    signal dbg_id_jump : std_logic;
    signal dbg_stall : std_logic;
    signal dbg_next_pc : std_logic_vector(31 downto 0);
    signal dbg_branch : std_logic;
    signal dbg_jr : std_logic;
    signal dbg_irq_take : std_logic;
    signal done : boolean := false;

    component mips_cpu is
        port (clk : in std_logic; rst : in std_logic; irq : in std_logic;
              imem_addr : out std_logic_vector(31 downto 0);
              imem_rd : in std_logic_vector(31 downto 0);
              dmem_addr : out std_logic_vector(31 downto 0);
              dmem_re : out std_logic;
              dmem_rd : in std_logic_vector(31 downto 0);
              dmem_wr_addr : out std_logic_vector(31 downto 0);
              dmem_we : out std_logic;
              dmem_be : out std_logic_vector(3 downto 0);
              dmem_wr_data : out std_logic_vector(31 downto 0);
              pc_out : out std_logic_vector(31 downto 0);
              dbg_if_id_instr : out std_logic_vector(31 downto 0);
              dbg_id_jump : out std_logic;
              dbg_stall : out std_logic;
              dbg_next_pc : out std_logic_vector(31 downto 0);
              dbg_branch : out std_logic;
              dbg_jr : out std_logic;
              dbg_irq_take : out std_logic);
    end component;
    for dut : mips_cpu use entity work.mips_cpu(rtl);
    type mem_t is array (0 to 4095) of std_logic_vector(31 downto 0);
    signal imem : mem_t := (others => (others => '0'));
    signal dmem : mem_t := (others => (others => '0'));
begin
    clk <= not clk after 5 ns when not done else '0';
    dut: mips_cpu
        port map (clk, rst, irq, imem_addr, imem_rd, dmem_addr, dmem_re, dmem_rd,
                  dmem_wr_addr, dmem_we, dmem_be, dmem_wr_data, pc_debug,
                  dbg_if_id_instr, dbg_id_jump, dbg_stall, dbg_next_pc, dbg_branch, dbg_jr, dbg_irq_take);

    load_proc: process
        file f : text; variable l : line; variable v : std_logic_vector(31 downto 0);
        variable idx : natural := 0;
    begin
        file_open(f, "test_cpu.mem", read_mode);
        while not endfile(f) and idx < 4096 loop
            readline(f, l);
            if l'length > 0 then hread(l, v); imem(idx) <= v; idx := idx + 1; end if;
        end loop;
        file_close(f); wait;
    end process;

    imem_proc: process (clk)
    begin
        if rising_edge(clk) then
            imem_rd <= imem(to_integer(unsigned(imem_addr(31 downto 2))) mod 4096);
        end if;
    end process;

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
    end process;

    mon: process (clk)
        variable n : natural := 0;
    begin
        if rising_edge(clk) then
            if n >= 95 and n < 260 then
                report "cyc " & integer'image(n) & " pc=0x" & to_hstring(pc_debug) &
                       " if_id=0x" & to_hstring(dbg_if_id_instr) & " stall=" & std_logic'image(dbg_stall) &
                       " br=" & std_logic'image(dbg_branch) & " jr=" & std_logic'image(dbg_jr) &
                       " irq_t=" & std_logic'image(dbg_irq_take) & " np=0x" & to_hstring(dbg_next_pc) &
                       " we=" & std_logic'image(dmem_we) & " wa=0x" & to_hstring(dmem_wr_addr) & " wd=0x" & to_hstring(dmem_wr_data);
            end if;
            n := n + 1;
            if dmem_we = '1' and dmem_wr_addr = x"20000000" then
                report "TOHOST at cyc " & integer'image(n);
                done <= true; std.env.stop;
            end if;
            if n > 600 then done <= true; report "stop"; std.env.stop; end if;
        end if;
    end process;

    stim: process
    begin
        rst <= '1'; wait for 25 ns; rst <= '0';
        wait for 3 us; irq <= '1'; wait for 20 ns; irq <= '0';
        wait for 5 us;
        std.env.stop;
    end process;
end architecture sim;
