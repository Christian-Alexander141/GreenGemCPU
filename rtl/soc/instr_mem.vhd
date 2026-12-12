-- GreenGemCPU - Instruktionsspeicher (BRAM, synchroner Leseport)
-- Initialisierung ueber impure function in der Signal-Deklaration
-- (INIT_FILE, ein 32-Bit-Wort hex pro Zeile) - funktioniert in Simulation
-- (GHDL) und als BRAM-Initialisierung in der Synthese.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity instr_mem is
    generic (
        DEPTH     : natural := 8192;          -- Anzahl 32-Bit-Worte (32 KiB bei 8192)
        INIT_FILE : string  := "program.mem"
    );
    port (
        clk  : in  std_logic;
        addr : in  std_logic_vector(31 downto 0);
        rd   : out std_logic_vector(31 downto 0)
    );
end entity instr_mem;

architecture rtl of instr_mem is
    type mem_t is array (0 to DEPTH - 1) of std_logic_vector(31 downto 0);

    impure function load_mem(fn : string; depth : natural) return mem_t is
        file     f   : text;
        variable l   : line;
        variable v   : std_logic_vector(31 downto 0);
        variable m   : mem_t := (others => (others => '0'));
        variable idx : natural := 0;
    begin
        if fn /= "" then
            file_open(f, fn, read_mode);
            while not endfile(f) and idx < depth loop
                readline(f, l);
                if l'length > 0 and l(l'left) /= '@' and l(l'left) /= '/' then
                    hread(l, v);
                    m(idx) := v;
                    idx := idx + 1;
                end if;
            end loop;
            file_close(f);
        end if;
        return m;
    end function load_mem;

    signal mem : mem_t := load_mem(INIT_FILE, DEPTH);
begin

    process (clk)
    begin
        if rising_edge(clk) then
            rd <= mem(to_integer(unsigned(addr(31 downto 2))) mod DEPTH);
        end if;
    end process;

end architecture rtl;
