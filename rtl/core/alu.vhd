-- GreenGemCPU - ALU inkl. getakteter HI/LO-Register fuer MULT/DIV/MTHI/MTLO
-- a, b: Operanden; op: ALU-Operation (siehe mips_pkg)
-- result: kombinatorisches 32-Bit-Ergebnis der aktuellen Operation
-- hi/lo: werden am Takt geschrieben, wenn op eine HI/LO-schreibende Op ist

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity alu is
    port (
        clk      : in  std_logic;
        rst      : in  std_logic;
        a        : in  std_logic_vector(31 downto 0);
        b        : in  std_logic_vector(31 downto 0);
        op       : in  std_logic_vector(4 downto 0);
        result   : out std_logic_vector(31 downto 0);
        hi       : out std_logic_vector(31 downto 0);
        lo       : out std_logic_vector(31 downto 0)
    );
end entity alu;

architecture rtl of alu is
    signal hi_r : std_logic_vector(31 downto 0) := (others => '0');
    signal lo_r : std_logic_vector(31 downto 0) := (others => '0');
begin

    hi <= hi_r;
    lo <= lo_r;

    -- kombinatorisches Ergebnis
    process (a, b, op, hi_r, lo_r)
        variable sa, sb   : signed(31 downto 0);
        variable ua, ub   : unsigned(31 downto 0);
        variable product  : signed(63 downto 0);
        variable productu : unsigned(63 downto 0);
        variable sh       : natural;
    begin
        sa := signed(a); sb := signed(b);
        ua := unsigned(a); ub := unsigned(b);
        case op is
            when ALU_ADD | ALU_ADDU => result <= std_logic_vector(sa + sb);
            when ALU_SUB | ALU_SUBU => result <= std_logic_vector(sa - sb);
            when ALU_AND  => result <= a and b;
            when ALU_OR   => result <= a or b;
            when ALU_XOR  => result <= a xor b;
            when ALU_NOR  => result <= a nor b;
            when ALU_SLT  =>
                if sa < sb then result <= x"00000001"; else result <= x"00000000"; end if;
            when ALU_SLTU =>
                if ua < ub then result <= x"00000001"; else result <= x"00000000"; end if;
            when ALU_SLL  => sh := to_integer(ub(4 downto 0)); result <= std_logic_vector(ua sll sh);
            when ALU_SRL  => sh := to_integer(ub(4 downto 0)); result <= std_logic_vector(ua srl sh);
            when ALU_SRA  => sh := to_integer(ub(4 downto 0)); result <= std_logic_vector(sa sra sh);
            when ALU_SLLV => sh := to_integer(ua(4 downto 0)); result <= std_logic_vector(unsigned(b) sll sh);
            when ALU_SRLV => sh := to_integer(ua(4 downto 0)); result <= std_logic_vector(unsigned(b) srl sh);
            when ALU_SRAV => sh := to_integer(ua(4 downto 0)); result <= std_logic_vector(signed(b) sra sh);
            when ALU_LUI  => result <= b(15 downto 0) & x"0000";
            when ALU_MFHI => result <= hi_r;
            when ALU_MFLO => result <= lo_r;
            when ALU_MULT =>
                product := sa * sb;
                result <= std_logic_vector(product(31 downto 0));
            when ALU_MULTU =>
                productu := ua * ub;
                result <= std_logic_vector(productu(31 downto 0));
            when ALU_DIV =>
                if sb /= 0 then result <= std_logic_vector(sa / sb); else result <= (others => '0'); end if;
            when ALU_DIVU =>
                if ub /= 0 then result <= std_logic_vector(ua / ub); else result <= (others => '0'); end if;
            when others  => result <= a; -- MTHI/MTLO: Durchreichen
        end case;
    end process;

    -- getaktete HI/LO-Aktualisierung
    process (clk)
        variable sa, sb   : signed(31 downto 0);
        variable ua, ub   : unsigned(31 downto 0);
        variable product  : signed(63 downto 0);
        variable productu : unsigned(63 downto 0);
    begin
        if rising_edge(clk) then
            if rst = '1' then
                hi_r <= (others => '0');
                lo_r <= (others => '0');
            else
                sa := signed(a); sb := signed(b);
                ua := unsigned(a); ub := unsigned(b);
                case op is
                    when ALU_MULT =>
                        product := sa * sb;
                        hi_r <= std_logic_vector(product(63 downto 32));
                        lo_r <= std_logic_vector(product(31 downto 0));
                    when ALU_MULTU =>
                        productu := ua * ub;
                        hi_r <= std_logic_vector(productu(63 downto 32));
                        lo_r <= std_logic_vector(productu(31 downto 0));
                    when ALU_DIV =>
                        if sb /= 0 then
                            hi_r <= std_logic_vector(sa rem sb);
                            lo_r <= std_logic_vector(sa / sb);
                        end if;
                    when ALU_DIVU =>
                        if ub /= 0 then
                            hi_r <= std_logic_vector(ua rem ub);
                            lo_r <= std_logic_vector(ua / ub);
                        end if;
                    when ALU_MTHI =>
                        hi_r <= a;
                    when ALU_MTLO =>
                        lo_r <= a;
                    when others =>
                        null;
                end case;
            end if;
        end if;
    end process;

end architecture rtl;
