-- GreenGemCPU - Timer/PWM-Block
-- 0x1000_0020 CTRL   : R/W bit0 enable, bit1 irq_enable
-- 0x1000_0024 PERIOD : R/W Periode in Takten (Umlauf bei count = PERIOD)
-- 0x1000_0028 DUTY   : R/W PWM-High-Zeit in Takten (pwm = '1' solange count < DUTY)
-- 0x1000_002C COUNT  : R Zaehlerstand; W quittiert den IRQ (und setzt count zurueck)
-- IRQ (level) bei jedem Umlauf, solange irq_enable gesetzt.
-- Einsatz: Taktraster fuer Schrittmotoren (PWM) und periodischer Tick-Interrupt.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity timer_pwm is
    port (
        clk    : in  std_logic;
        rst    : in  std_logic;
        sel    : in  std_logic;
        offs   : in  std_logic_vector(3 downto 0);
        we     : in  std_logic;
        wdata  : in  std_logic_vector(31 downto 0);
        rdata  : out std_logic_vector(31 downto 0);
        pwm    : out std_logic;
        irq    : out std_logic
    );
end entity timer_pwm;

architecture rtl of timer_pwm is
    signal ctrl_r    : std_logic_vector(31 downto 0) := (others => '0');
    signal period_r  : std_logic_vector(31 downto 0) := x"0000FFFF";
    signal duty_r    : std_logic_vector(31 downto 0) := x"00008000";
    signal count_r   : std_logic_vector(31 downto 0) := (others => '0');
    signal irq_flag  : std_logic := '0';
begin

    pwm <= '1' when unsigned(count_r) < unsigned(duty_r) else '0';
    irq <= irq_flag and ctrl_r(1);

    rdata <= ctrl_r   when offs = x"0" else
             period_r when offs = x"4" else
             duty_r   when offs = x"8" else
             count_r  when offs = x"C" else
             (others => '0');

    process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                ctrl_r   <= (others => '0');
                period_r <= x"0000FFFF";
                duty_r   <= x"00008000";
                count_r  <= (others => '0');
                irq_flag <= '0';
            else
                -- Schreibzugriff
                if sel = '1' and we = '1' then
                    case offs is
                        when x"0" => ctrl_r <= wdata;
                        when x"4" => period_r <= wdata;
                        when x"8" => duty_r <= wdata;
                        when x"C" => irq_flag <= '0'; count_r <= (others => '0');
                        when others => null;
                    end case;
                end if;

                -- Zaehler
                if ctrl_r(0) = '1' then
                    if unsigned(count_r) >= unsigned(period_r) then
                        count_r  <= (others => '0');
                        irq_flag <= '1';
                    else
                        count_r <= std_logic_vector(unsigned(count_r) + 1);
                    end if;
                end if;
            end if;
        end if;
    end process;

end architecture rtl;
