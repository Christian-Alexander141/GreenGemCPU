-- GreenGemCPU - GPIO-Block (32 Bit)
-- 0x1000_0010 OUT : R/W Ausgangsregister
-- 0x1000_0014 IN  : R  Eingangs-Pins
-- Einsatz in der Schleifanlage: Schrittimpulse, Richtung, Spindel-Freigabe (OUT)
-- Endschalter, Drehgeber, Taster (IN).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity gpio is
    port (
        clk      : in  std_logic;
        rst      : in  std_logic;
        sel      : in  std_logic;
        offs     : in  std_logic_vector(3 downto 0);
        we       : in  std_logic;
        wdata    : in  std_logic_vector(31 downto 0);
        rdata    : out std_logic_vector(31 downto 0);
        pins_out : out std_logic_vector(31 downto 0);
        pins_in  : in  std_logic_vector(31 downto 0)
    );
end entity gpio;

architecture rtl of gpio is
    signal out_reg : std_logic_vector(31 downto 0) := (others => '0');
begin

    pins_out <= out_reg;

    rdata <= out_reg when offs = x"0" else
             pins_in  when offs = x"4" else
             (others => '0');

    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                out_reg <= (others => '0');
            elsif sel = '1' and we = '1' and offs = x"0" then
                out_reg <= wdata;
            end if;
        end if;
    end process;

end architecture rtl;
