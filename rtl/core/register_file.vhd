-- GreenGemCPU - 32 x 32 Bit Registerdatei
-- 2 Leseports (asynchron), 1 Schreibport (Taktflankensteuerung)
-- $zero (Register 0) ist fest auf 0 verdrahtet.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity register_file is
    port (
        clk       : in  std_logic;
        rst       : in  std_logic;
        rs_addr   : in  std_logic_vector(4 downto 0);
        rt_addr   : in  std_logic_vector(4 downto 0);
        rd_addr   : in  std_logic_vector(4 downto 0);
        write_data: in  std_logic_vector(31 downto 0);
        reg_write : in  std_logic;
        rs_data   : out std_logic_vector(31 downto 0);
        rt_data   : out std_logic_vector(31 downto 0)
    );
end entity register_file;

architecture rtl of register_file is
    type reg_array_t is array (0 to 31) of std_logic_vector(31 downto 0);
    signal regs : reg_array_t := (others => (others => '0'));
begin

    -- asynchrone Leseports
    rs_data <= regs(to_integer(unsigned(rs_addr))) when unsigned(rs_addr) /= 0 else (others => '0');
    rt_data <= regs(to_integer(unsigned(rt_addr))) when unsigned(rt_addr) /= 0 else (others => '0');

    -- Schreiben auf der fallenden Flanke: WB schreibt in der ersten Zyklushaelfte,
    -- ID liest in der zweiten -> auch Distanz-3-Abhaengigkeiten (z.B. jal -> jr $ra)
    -- sehen den neuen Wert ohne zusaetzlichen Stall.
    process (clk)
    begin
        if falling_edge(clk) then
            if rst = '1' then
                regs <= (others => (others => '0'));
            elsif reg_write = '1' and unsigned(rd_addr) /= 0 then
                regs(to_integer(unsigned(rd_addr))) <= write_data;
            end if;
        end if;
    end process;

end architecture rtl;
