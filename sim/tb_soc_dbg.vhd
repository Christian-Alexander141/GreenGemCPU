library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_soc_dbg is
end entity;

architecture sim of tb_soc_dbg is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal uart_txd, uart_rxd : std_logic := '1';
    signal gpio_out : std_logic_vector(31 downto 0);
    signal gpio_in  : std_logic_vector(31 downto 0) := (others => '0');
    signal pwm : std_logic;
    signal pc : std_logic_vector(31 downto 0);
    signal uart_state : std_logic_vector(1 downto 0);
    signal uart_cnt, uart_div : std_logic_vector(31 downto 0);
    signal done : boolean := false;
begin
    clk <= not clk after 5 ns when not done else '0';
    dut: entity work.soc
        generic map (INIT_FILE => "program.mem", DATA_INIT => "program_data.mem")
        port map (clk, rst, uart_txd, uart_rxd, gpio_out, gpio_in, pwm, pc, uart_state, uart_cnt, uart_div);

    mon: process (clk)
        variable n : natural := 0;
    begin
        if rising_edge(clk) then
            if n mod 1000 = 0 and n < 20000 then
                report "cyc " & integer'image(n) & " pc=0x" & to_hstring(pc) &
                       " txd=" & std_logic'image(uart_txd) & " gpio=0x" & to_hstring(gpio_out) &
                       " ustate=" & to_hstring(uart_state) & " ucnt=0x" & to_hstring(uart_cnt) &
                       " udiv=0x" & to_hstring(uart_div);
            end if;
            n := n + 1;
            if n > 20000 then
                report "last pc=0x" & to_hstring(pc) & " gpio=0x" & to_hstring(gpio_out);
                done <= true;
                std.env.stop;
            end if;
        end if;
    end process;

    stim: process
    begin
        rst <= '1';
        wait for 25 ns;
        rst <= '0';
        wait for 300 us;
        std.env.stop;
    end process;
end architecture;
