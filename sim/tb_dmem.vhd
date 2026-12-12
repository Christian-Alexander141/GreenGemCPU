library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_dmem is
end entity;

architecture sim of tb_dmem is
    signal clk : std_logic := '0';
    signal raddr : std_logic_vector(31 downto 0) := (others => '0');
    signal rd : std_logic_vector(31 downto 0);
    signal wen : std_logic := '0';
    signal waddr : std_logic_vector(31 downto 0) := (others => '0');
    signal be : std_logic_vector(3 downto 0) := (others => '0');
    signal wdata : std_logic_vector(31 downto 0) := (others => '0');
begin
    clk <= not clk after 5 ns;
    dut: entity work.data_mem
        generic map (DEPTH => 4096, INIT_FILE => "program_data.mem")
        port map (clk, raddr, rd, wen, waddr, be, wdata);

    mon: process (clk)
        variable n : natural := 0;
    begin
        if rising_edge(clk) then
            if n < 8 then
                report "edge " & integer'image(n) & " rd=0x" & to_hstring(rd) & " raddr=0x" & to_hstring(raddr);
            end if;
            n := n + 1;
        end if;
    end process;

    process
    begin
        wait for 20 ns;
        raddr <= x"00000000";
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        report "mem[0] = 0x" & to_hstring(rd);
        raddr <= x"00000004";
        wait until rising_edge(clk);
        wait for 1 ns;
        report "mem[1] = 0x" & to_hstring(rd);
        std.env.stop;
    end process;
end architecture;
