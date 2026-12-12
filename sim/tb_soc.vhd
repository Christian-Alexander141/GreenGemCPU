-- GreenGemCPU - Testbench SoC (End-to-End mit Demo-Programm)
-- Laedt sw/demo.s (assembliert: program.mem + program_data.mem aus sim/),
-- dekodiert die UART-TX-Leitung und vergleicht mit dem erwarteten Banner.
-- Start im sim/-Verzeichnis.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity tb_soc is
end entity tb_soc;

architecture sim of tb_soc is
    signal clk      : std_logic := '0';
    signal rst      : std_logic := '1';
    signal uart_txd : std_logic;
    signal uart_rxd : std_logic := '1';
    signal gpio_out : std_logic_vector(31 downto 0);
    signal gpio_in  : std_logic_vector(31 downto 0) := (others => '0');
    signal pwm_out  : std_logic;
    signal pc_debug : std_logic_vector(31 downto 0);
    signal done     : boolean := false;

    constant BIT_NS : time := 8_680 ns; -- 100 MHz / 115200 = 868 Takte = 8,68 us
begin

    clk <= not clk after 5 ns when not done else '0';

    dut: entity work.soc
        generic map (INIT_FILE => "program.mem", DATA_INIT => "program_data.mem")
        port map (clk => clk, rst => rst, uart_txd => uart_txd, uart_rxd => uart_rxd,
                  gpio_out => gpio_out, gpio_in => gpio_in, pwm_out => pwm_out,
                  pc_debug => pc_debug);

    -- UART-TX dekodieren und Zeichen sammeln
    rx_proc: process
        variable byte_v  : std_logic_vector(7 downto 0);
        variable collected : string(1 to 128);
        variable n : natural := 0;
        variable expected : string(1 to 49) :=
            "GreenGemCPU bereit" & character'val(13) & character'val(10) &
            "UART-Echo + Timer-IRQ aktiv" & character'val(13) & character'val(10);
        variable errors : natural := 0;
    begin
        -- Reset
        rst <= '1';
        wait for 25 ns;
        rst <= '0';

        -- Zeichen von der TX-Leitung einsammeln (Startbit = fallende Flanke)
        while n < 49 and not done loop
            wait until falling_edge(uart_txd);
            wait for BIT_NS + BIT_NS / 2; -- Mitte des ersten Datenbits
            for i in 0 to 7 loop
                byte_v(i) := uart_txd;
                wait for BIT_NS;
            end loop;
            n := n + 1;
            collected(n) := character'val(to_integer(unsigned(byte_v)));
            report "rx char " & integer'image(n) & " = 0x" & to_hstring(byte_v);
            wait for BIT_NS / 2;      -- Rest des Stopbits
            wait until uart_txd = '1'; -- Frame sicher beendet, dann naechster Start
        end loop;

        report "UART empfangen: " & collected(1 to n) severity note;
        if collected(1 to n) /= expected(1 to n) then
            report "TB_SOC: UART-Banner falsch" severity error;
            errors := errors + 1;
        end if;
        if gpio_out(0) /= '1' then
            report "TB_SOC: GPIO LED0 nicht gesetzt" severity error;
            errors := errors + 1;
        end if;
        if errors = 0 then
            report "TB_SOC: ALLE TESTS BESTANDEN" severity note;
        end if;
        assert errors = 0 report "TB_SOC FAILED" severity failure;
        done <= true;
        std.env.stop;
    end process rx_proc;

    -- Timeout
    timeout_proc: process
    begin
        wait for 20 ms;
        if not done then
            report "TB_SOC: TIMEOUT" severity failure;
            std.env.stop;
        end if;
    end process timeout_proc;

end architecture sim;
