-- GreenGemCPU - Datenspeicher (BRAM, dual-port: Port A lesen, Port B schreiben
-- mit Byte-Enable). Wortorganisiert, 4 Byte pro Wort.
-- Init ueber impure function in der Signal-Deklaration (einziger Treiber von
-- mem bleibt der Taktprozess; wichtig fuer BRAM-Init in der Synthese).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity data_mem is
    generic (
        DEPTH     : natural := 4096;          -- Worte (16 KiB bei 4096)
        INIT_FILE : string  := "data.mem"
    );
    port (
        clk    : in  std_logic;
        raddr  : in  std_logic_vector(31 downto 0);
        rd     : out std_logic_vector(31 downto 0);
        wen    : in  std_logic;
        waddr  : in  std_logic_vector(31 downto 0);
        be     : in  std_logic_vector(3 downto 0);
        wdata  : in  std_logic_vector(31 downto 0)
    );
end entity data_mem;

architecture rtl of data_mem is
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
        variable idx : natural;
    begin
        if rising_edge(clk) then
            -- Leseport A
            rd <= mem(to_integer(unsigned(raddr(31 downto 2))) mod DEPTH);
            -- Schreibport B
            if wen = '1' then
                idx := to_integer(unsigned(waddr(31 downto 2))) mod DEPTH;
                for i in 0 to 3 loop
                    if be(i) = '1' then
                        mem(idx)((8 * i + 7) downto (8 * i)) <= wdata((8 * i + 7) downto (8 * i));
                    end if;
                end loop;
            end if;
        end if;
    end process;

end architecture rtl;
