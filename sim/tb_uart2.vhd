library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_uart2 is
end entity;

architecture sim of tb_uart2 is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal sel : std_logic := '0';
    signal offs : std_logic_vector(3 downto 0) := (others => '0');
    signal we : std_logic := '0';
    signal wdata : std_logic_vector(31 downto 0) := (others => '0');
    signal rdata : std_logic_vector(31 downto 0);
    signal txd, rxd : std_logic;
    signal done : boolean := false;
begin
    clk <= not clk after 5 ns when not done else '0';
    dut: entity work.uart
        generic map (CLK_FREQ_HZ => 100000000, BAUD => 115200)
        port map (clk, rst, sel, offs, we, wdata, rdata, txd, rxd);
    rxd <= '1';

    mon: process (clk)
        variable n : natural := 0;
    begin
        if rising_edge(clk) then
            if n mod 200 = 0 and n < 2000 then
                report "cyc " & integer'image(n) & " txd=" & std_logic'image(txd);
            end if;
            n := n + 1;
        end if;
    end process;

    stim: process
    begin
        rst <= '1'; wait for 25 ns; rst <= '0';
        wait until rising_edge(clk);
        sel <= '1'; offs <= x"0"; we <= '1'; wdata <= x"00000047"; -- 'G'
        wait until rising_edge(clk);
        we <= '0'; offs <= x"4"; -- danach wie im SoC: STATUS pollen
        wait for 200 us;
        done <= true;
        std.env.stop;
    end process;
end architecture;
