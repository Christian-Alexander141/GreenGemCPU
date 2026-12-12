-- GreenGemCPU - Testbench UART (TX senden + Loopback RX)
-- Kleine Taktfrequenz fuer schnelle Simulation: 1000 Hz Takt, 100 Baud -> 10 Takte/Bit
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_uart is
end entity tb_uart;

architecture sim of tb_uart is
    signal clk    : std_logic := '0';
    signal rst    : std_logic := '1';
    signal sel    : std_logic := '0';
    signal offs   : std_logic_vector(3 downto 0) := (others => '0');
    signal we     : std_logic := '0';
    signal wdata  : std_logic_vector(31 downto 0) := (others => '0');
    signal rdata  : std_logic_vector(31 downto 0);
    signal txd    : std_logic;
    signal rxd    : std_logic;
    signal done   : boolean := false;
begin

    clk <= not clk after 500 us when not done else '0'; -- 1 kHz
    rxd <= txd; -- Loopback

    dut: entity work.uart
        generic map (CLK_FREQ_HZ => 1000, BAUD => 100)
        port map (clk => clk, rst => rst, sel => sel, offs => offs, we => we,
                  wdata => wdata, rdata => rdata, txd => txd, rxd => rxd);

    process
        variable errors : natural := 0;
        variable rxbyte : std_logic_vector(7 downto 0);
    begin
        rst <= '1'; wait for 3 ms; rst <= '0';
        wait until rising_edge(clk);

        -- Byte 0xA5 senden (DATA-Register beschreiben)
        sel <= '1'; offs <= x"0"; we <= '1'; wdata <= x"000000a5";
        wait until rising_edge(clk);
        sel <= '0'; we <= '0';

        -- Senden dauert 10 Bits * 10 Takte = 100 Takte = 100 ms
        wait for 150 ms;

        -- Empfang sollte anliegen: STATUS bit0
        sel <= '1'; offs <= x"4"; wait for 1 us;
        if rdata(0) /= '1' then
            report "FAIL uart rx_valid nicht gesetzt" severity error;
            errors := errors + 1;
        end if;
        -- RX-Daten lesen (loescht rx_valid am naechsten Takt)
        offs <= x"0"; wait until rising_edge(clk); wait for 1 us;
        rxbyte := rdata(7 downto 0);
        sel <= '0';
        wait until rising_edge(clk); -- Loeschen wirksam werden lassen
        if rxbyte /= x"a5" then
            report "FAIL uart loopback: got 0x" & to_hstring(rxbyte) severity error;
            errors := errors + 1;
        end if;
        -- nach Lesen darf rx_valid wieder 0 sein
        sel <= '1'; offs <= x"4"; wait for 1 us;
        if rdata(0) /= '0' then
            report "FAIL uart rx_valid nicht geloescht" severity error;
            errors := errors + 1;
        end if;
        sel <= '0';

        if errors = 0 then
            report "TB_UART: ALLE TESTS BESTANDEN" severity note;
        end if;
        assert errors = 0 report "TB_UART FAILED" severity failure;
        done <= true;
        std.env.stop;
    end process;

end architecture sim;
