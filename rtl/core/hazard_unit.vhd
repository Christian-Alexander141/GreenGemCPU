-- GreenGemCPU - Hazard-Einheit
-- 1) Load-Use-Hazard: loadende Instruktion in EX liefert ihr Ergebnis erst in MEM.
--    Abhaengige Instruktionen in ID (inkl. Branch/jr, die Operanden in EX lesen)
--    muessen einen Takt pausieren.
-- 2) Store-Load-Hazard: Store in MEM schreibt erst am Ende von MEM; ein Load in EX
--    derselben Adresse wuerde den alten Wert lesen -> 1 Takt Stall.
-- Forwarding selbst geschieht kombinatorisch im mips_cpu.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity hazard_unit is
    port (
        id_ex_mem_read : in  std_logic;              -- Load in EX?
        id_ex_rt       : in  std_logic_vector(4 downto 0);
        id_rs          : in  std_logic_vector(4 downto 0);
        id_rt          : in  std_logic_vector(4 downto 0);
        id_branch      : in  std_logic;              -- (reserviert)
        id_ex_load     : in  std_logic;              -- Load in EX (gueltig)
        ex_mem_store   : in  std_logic;              -- Store in MEM
        ex_mem_addr    : in  std_logic_vector(31 downto 0);
        ex_addr        : in  std_logic_vector(31 downto 0); -- Adresse des Load in EX
        stall          : out std_logic;
        flush_id_ex    : out std_logic
    );
end entity hazard_unit;

architecture rtl of hazard_unit is
begin

    process (id_ex_mem_read, id_ex_rt, id_rs, id_rt, id_ex_load,
             ex_mem_store, ex_mem_addr, ex_addr)
    begin
        if (id_ex_mem_read = '1' and (id_ex_rt = id_rs or id_ex_rt = id_rt)) or
           (id_ex_load = '1' and ex_mem_store = '1' and ex_mem_addr = ex_addr) then
            stall <= '1';
            flush_id_ex <= '1';
        else
            stall <= '0';
            flush_id_ex <= '0';
        end if;
    end process;

end architecture rtl;
