-- GreenGemCPU - MIPS-kompatibler 5-Stufen-Pipeline-Kern (32 Bit)
-- Stufen: IF - ID - EX - MEM - WB
--  * Branches werden in EX aufgeloest (Flush von IF/ID + ID/EX)
--  * j/jal und eret werden in ID aufgeloest (Flush von IF/ID)
--  * jr/jalr werden in EX aufgeloest (Ziel = geforwardeter rs-Wert)
--  * Load-Use-Hazard: 1 Takt Stall (hazard_unit), Forwarding kombinatorisch
--  * Interrupt: wird in EX genommen (EPC = PC der Instruktion in EX),
--    Vektor 0x00000080, Ruecksprung per eret (minimales CP0: Status/Cause/EPC)
--  * kein Delay-Slot (dokumentierte Abweichung zur klassischen MIPS-ISA)
--
-- Speicher-Schnittstellen (Harvard):
--  * Instruktionsspeicher: synchroner Leseport, Adresse = pc (IF)
--  * Datenspeicher: dual-port. Leseadresse in EX (alu_out), Schreibport in MEM
--    (ex_mem_alu_out) - das BRAM-Leseergebnis steht so rechtzeitig in MEM
--    am MEM/WB-Uebergang und fuer Forwarding zur Verfuegung.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity mips_cpu is
    port (
        clk          : in  std_logic;
        rst          : in  std_logic;
        irq          : in  std_logic;
        -- Instruktionsspeicher (synchroner Leseport)
        imem_addr    : out std_logic_vector(31 downto 0);
        imem_rd      : in  std_logic_vector(31 downto 0);
        -- Datenspeicher / Bus
        dmem_addr    : out std_logic_vector(31 downto 0); -- Leseadresse (EX)
        dmem_re      : out std_logic;                     -- Lesezugriff aktiv (EX)
        dmem_rd      : in  std_logic_vector(31 downto 0);
        dmem_wr_addr : out std_logic_vector(31 downto 0); -- Schreibadresse (MEM)
        dmem_we      : out std_logic;
        dmem_be      : out std_logic_vector(3 downto 0);
        dmem_wr_data : out std_logic_vector(31 downto 0);
        -- Debug
        pc_out       : out std_logic_vector(31 downto 0);
        dbg_if_id_instr : out std_logic_vector(31 downto 0);
        dbg_id_jump     : out std_logic;
        dbg_stall       : out std_logic;
        dbg_next_pc     : out std_logic_vector(31 downto 0);
        dbg_branch      : out std_logic;
        dbg_jr          : out std_logic;
        dbg_irq_take    : out std_logic
    );
end entity mips_cpu;

architecture rtl of mips_cpu is

    -- IF
    signal pc       : std_logic_vector(31 downto 0) := RESET_VECTOR;
    signal pc_plus4 : std_logic_vector(31 downto 0);
    signal next_pc  : std_logic_vector(31 downto 0);

    -- IF/ID
    signal if_id_instr : std_logic_vector(31 downto 0) := (others => '0');
    signal if_id_pc4   : std_logic_vector(31 downto 0) := (others => '0');

    -- ID
    signal id_opcode   : std_logic_vector(5 downto 0);
    signal id_rs       : std_logic_vector(4 downto 0);
    signal id_rt       : std_logic_vector(4 downto 0);
    signal id_rd       : std_logic_vector(4 downto 0);
    signal id_shamt    : std_logic_vector(4 downto 0);
    signal id_funct    : std_logic_vector(5 downto 0);
    signal id_imm      : std_logic_vector(15 downto 0);
    signal id_ctrl     : ctrl_t;
    signal imm_ext     : std_logic_vector(31 downto 0);
    signal reg_rs      : std_logic_vector(31 downto 0);
    signal reg_rt      : std_logic_vector(31 downto 0);
    signal jump_target : std_logic_vector(31 downto 0);
    signal id_jump     : std_logic;
    signal id_eret     : std_logic;

    -- ID/EX
    signal id_ex_ctrl   : ctrl_t := CTRL_NOP;
    signal id_ex_pc4    : std_logic_vector(31 downto 0) := (others => '0');
    signal id_ex_rs_val : std_logic_vector(31 downto 0) := (others => '0');
    signal id_ex_rt_val : std_logic_vector(31 downto 0) := (others => '0');
    signal id_ex_imm    : std_logic_vector(31 downto 0) := (others => '0');
    signal id_ex_shamt  : std_logic_vector(4 downto 0) := (others => '0');
    signal id_ex_rs     : std_logic_vector(4 downto 0) := (others => '0');
    signal id_ex_rt     : std_logic_vector(4 downto 0) := (others => '0');
    signal id_ex_rd     : std_logic_vector(4 downto 0) := (others => '0');

    -- EX
    signal fwd_a, fwd_b : std_logic_vector(31 downto 0);
    signal ex_mem_fwd_val : std_logic_vector(31 downto 0);
    signal alu_a, alu_b : std_logic_vector(31 downto 0);
    signal alu_out      : std_logic_vector(31 downto 0);
    signal alu_zero     : std_logic;
    signal branch_taken : std_logic;
    signal jr_taken     : std_logic;
    signal branch_target: std_logic_vector(31 downto 0);
    signal stall        : std_logic;
    signal irq_take     : std_logic;

    -- EX/MEM
    signal ex_mem_mem_read   : std_logic := '0';
    signal ex_mem_mem_write  : std_logic := '0';
    signal ex_mem_load_type  : std_logic_vector(2 downto 0) := LD_NONE;
    signal ex_mem_store_type : std_logic_vector(1 downto 0) := ST_NONE;
    signal ex_mem_wb_src     : std_logic_vector(1 downto 0) := WB_ALU;
    signal ex_mem_reg_write  : std_logic := '0';
    signal ex_mem_write_reg  : std_logic_vector(4 downto 0) := (others => '0');
    signal ex_mem_alu_out    : std_logic_vector(31 downto 0) := (others => '0');
    signal ex_mem_rt_val     : std_logic_vector(31 downto 0) := (others => '0');
    signal ex_mem_pc4        : std_logic_vector(31 downto 0) := (others => '0');

    -- MEM
    signal load_val : std_logic_vector(31 downto 0);

    -- MEM/WB
    signal mem_wb_reg_write : std_logic := '0';
    signal mem_wb_wb_src    : std_logic_vector(1 downto 0) := WB_ALU;
    signal mem_wb_write_reg : std_logic_vector(4 downto 0) := (others => '0');
    signal mem_wb_alu_out   : std_logic_vector(31 downto 0) := (others => '0');
    signal mem_wb_mem_data  : std_logic_vector(31 downto 0) := (others => '0');
    signal mem_wb_pc4       : std_logic_vector(31 downto 0) := (others => '0');
    signal wb_result        : std_logic_vector(31 downto 0);

    -- CP0
    signal cp0_rd_data : std_logic_vector(31 downto 0);
    signal cp0_status  : std_logic_vector(31 downto 0);
    signal cp0_cause   : std_logic_vector(31 downto 0);
    signal epc         : std_logic_vector(31 downto 0);

begin

    ---------------------------------------------------------------------------
    -- IF
    ---------------------------------------------------------------------------
    pc_plus4  <= std_logic_vector(unsigned(pc) + 4);
    imem_addr <= next_pc;   -- synchroner BRAM-Leseport: Adresse eine Stufe frueher
    pc_out    <= pc;

    dbg_if_id_instr <= if_id_instr;
    dbg_id_jump     <= id_jump;
    dbg_stall       <= stall;
    dbg_next_pc     <= next_pc;
    dbg_branch      <= branch_taken;
    dbg_jr          <= jr_taken;
    dbg_irq_take    <= irq_take;

    branch_target <= std_logic_vector(unsigned(id_ex_pc4) +
                                      unsigned(id_ex_imm(29 downto 0) & "00"));
    jump_target   <= if_id_pc4(31 downto 28) & if_id_instr(25 downto 0) & "00";

    id_jump <= id_ctrl.jump and id_ctrl.valid;
    id_eret <= id_ctrl.eret and id_ctrl.valid;
    jr_taken <= id_ex_ctrl.jump_reg and id_ex_ctrl.valid;

    next_pc <= RESET_VECTOR when rst = '1' else
               pc            when stall = '1'        else
               IRQ_VECTOR    when irq_take = '1'   else
               branch_target when branch_taken='1' else
               fwd_a         when jr_taken = '1'  else
               jump_target   when id_jump = '1'    else
               epc           when id_eret = '1'   else
               pc_plus4;

    ---------------------------------------------------------------------------
    -- ID
    ---------------------------------------------------------------------------
    id_opcode <= if_id_instr(31 downto 26);
    id_rs     <= if_id_instr(25 downto 21);
    id_rt     <= if_id_instr(20 downto 16);
    id_rd     <= if_id_instr(15 downto 11);
    id_shamt  <= if_id_instr(10 downto 6);
    id_funct  <= if_id_instr(5 downto 0);
    id_imm    <= if_id_instr(15 downto 0);

    ctrl_inst: entity work.control_unit
        port map (opcode => id_opcode, funct => id_funct, rs => id_rs, rt => id_rt,
                  ctrl => id_ctrl);

    regfile_inst: entity work.register_file
        port map (
            clk        => clk,
            rst        => rst,
            rs_addr    => id_rs,
            rt_addr    => id_rt,
            rd_addr    => mem_wb_write_reg,
            write_data => wb_result,
            reg_write  => mem_wb_reg_write,
            rs_data    => reg_rs,
            rt_data    => reg_rt
        );

    with id_ctrl.imm_zero select imm_ext <=
        x"0000" & id_imm   when '1',
        sign_ext16(id_imm) when others;

    ---------------------------------------------------------------------------
    -- Hazard + CP0
    ---------------------------------------------------------------------------
    hazard_inst: entity work.hazard_unit
        port map (
            id_ex_mem_read => id_ex_ctrl.mem_read,
            id_ex_rt       => id_ex_rt,
            id_rs          => id_rs,
            id_rt          => id_rt,
            id_branch      => '0',
            id_ex_load     => id_ex_ctrl.mem_read and id_ex_ctrl.valid,
            ex_mem_store   => ex_mem_mem_write,
            ex_mem_addr    => ex_mem_alu_out,
            ex_addr        => alu_out,
            stall          => stall,
            flush_id_ex    => open
        );

    irq_take <= irq and id_ex_ctrl.valid and (not stall) and
                cp0_status(STATUS_IE) and not cp0_status(STATUS_EXL);

    cp0_inst: entity work.cp0
        port map (
            clk        => clk,
            rst        => rst,
            rd_index   => id_rd,
            rd_data    => cp0_rd_data,
            we_mtc0    => id_ex_ctrl.mtc0 and id_ex_ctrl.valid,
            mtc0_index => id_ex_rd,
            mtc0_data  => fwd_b,
            irq_take   => irq_take,
            epc_in     => std_logic_vector(unsigned(id_ex_pc4) - 4),
            eret       => id_eret,
            status     => cp0_status,
            cause      => cp0_cause,
            epc        => epc
        );

    ---------------------------------------------------------------------------
    -- EX: Forwarding, ALU, Branch-Entscheid
    ---------------------------------------------------------------------------
    -- korrekter WB-Wert der Instruktion in MEM (je nach wb_src)
    with ex_mem_wb_src select ex_mem_fwd_val <=
        ex_mem_alu_out when WB_ALU,
        load_val       when WB_MEM,
        ex_mem_pc4     when WB_PC4,
        ex_mem_alu_out when others;

    fwd_a <= ex_mem_fwd_val when (ex_mem_reg_write = '1' and
                                  ex_mem_write_reg /= "00000" and ex_mem_write_reg = id_ex_rs) else
             wb_result      when (mem_wb_reg_write = '1' and
                                  mem_wb_write_reg /= "00000" and mem_wb_write_reg = id_ex_rs) else
             id_ex_rs_val;

    fwd_b <= ex_mem_fwd_val when (ex_mem_reg_write = '1' and
                                  ex_mem_write_reg /= "00000" and ex_mem_write_reg = id_ex_rt) else
             wb_result      when (mem_wb_reg_write = '1' and
                                  mem_wb_write_reg /= "00000" and mem_wb_write_reg = id_ex_rt) else
             id_ex_rt_val;

    alu_a <= cp0_rd_data when id_ex_ctrl.mfc0 = '1' else
             fwd_b       when (id_ex_ctrl.alu_src = '1' and
                              (id_ex_ctrl.alu_op = ALU_SLL or id_ex_ctrl.alu_op = ALU_SRL or
                               id_ex_ctrl.alu_op = ALU_SRA)) else
             fwd_a;

    alu_b <= std_logic_vector(resize(unsigned(id_ex_shamt), 32))
                              when (id_ex_ctrl.alu_src = '1' and
                                    (id_ex_ctrl.alu_op = ALU_SLL or id_ex_ctrl.alu_op = ALU_SRL or
                                     id_ex_ctrl.alu_op = ALU_SRA)) else
             id_ex_imm when id_ex_ctrl.alu_src = '1' else
             fwd_b;

    alu_inst: entity work.alu
        port map (clk => clk, rst => rst, a => alu_a, b => alu_b,
                  op => id_ex_ctrl.alu_op, result => alu_out, hi => open, lo => open);

    alu_zero <= '1' when alu_out = x"00000000" else '0';

    branch_proc: process (id_ex_ctrl, alu_zero, fwd_a)
    begin
        if id_ex_ctrl.valid = '0' or id_ex_ctrl.branch = BR_NONE then
            branch_taken <= '0';
        else
            case id_ex_ctrl.branch is
                when BR_BEQ  => branch_taken <= alu_zero;
                when BR_BNE  => branch_taken <= not alu_zero;
                when BR_BLEZ => branch_taken <= fwd_a(31) or alu_zero;
                when BR_BGTZ => branch_taken <= (not fwd_a(31)) and (not alu_zero);
                when BR_BLTZ => branch_taken <= fwd_a(31);
                when BR_BGEZ => branch_taken <= not fwd_a(31);
                when others  => branch_taken <= '0';
            end case;
        end if;
    end process branch_proc;

    ---------------------------------------------------------------------------
    -- MEM: Byte-Enable, Store-Daten, Load-Ausrichtung
    ---------------------------------------------------------------------------
    dmem_addr    <= alu_out;
    dmem_re      <= id_ex_ctrl.mem_read and id_ex_ctrl.valid;
    dmem_wr_addr <= ex_mem_alu_out;
    dmem_we      <= ex_mem_mem_write;

    be_proc: process (ex_mem_store_type, ex_mem_alu_out)
    begin
        case ex_mem_store_type is
            when ST_SW =>
                dmem_be <= "1111";
            when ST_SH =>
                if ex_mem_alu_out(1) = '0' then
                    dmem_be <= "0011";
                else
                    dmem_be <= "1100";
                end if;
            when ST_SB =>
                case ex_mem_alu_out(1 downto 0) is
                    when "00"   => dmem_be <= "0001";
                    when "01"   => dmem_be <= "0010";
                    when "10"   => dmem_be <= "0100";
                    when others => dmem_be <= "1000";
                end case;
            when others =>
                dmem_be <= "0000";
        end case;
    end process be_proc;

    with ex_mem_store_type select dmem_wr_data <=
        ex_mem_rt_val                                  when ST_SW,
        ex_mem_rt_val(15 downto 0) & ex_mem_rt_val(15 downto 0) when ST_SH,
        ex_mem_rt_val(7 downto 0) & ex_mem_rt_val(7 downto 0) &
        ex_mem_rt_val(7 downto 0) & ex_mem_rt_val(7 downto 0)   when ST_SB,
        (others => '0') when others;

    load_proc: process (ex_mem_load_type, ex_mem_alu_out, dmem_rd)
    begin
        case ex_mem_load_type is
            when LD_LW =>
                load_val <= dmem_rd;
            when LD_LH =>
                if ex_mem_alu_out(1) = '0' then
                    load_val <= sign_ext16(dmem_rd(15 downto 0));
                else
                    load_val <= sign_ext16(dmem_rd(31 downto 16));
                end if;
            when LD_LHU =>
                if ex_mem_alu_out(1) = '0' then
                    load_val <= x"0000" & dmem_rd(15 downto 0);
                else
                    load_val <= x"0000" & dmem_rd(31 downto 16);
                end if;
            when LD_LB =>
                case ex_mem_alu_out(1 downto 0) is
                    when "00"   => load_val <= sign_ext8(dmem_rd(7 downto 0));
                    when "01"   => load_val <= sign_ext8(dmem_rd(15 downto 8));
                    when "10"   => load_val <= sign_ext8(dmem_rd(23 downto 16));
                    when others => load_val <= sign_ext8(dmem_rd(31 downto 24));
                end case;
            when LD_LBU =>
                case ex_mem_alu_out(1 downto 0) is
                    when "00"   => load_val <= x"000000" & dmem_rd(7 downto 0);
                    when "01"   => load_val <= x"000000" & dmem_rd(15 downto 8);
                    when "10"   => load_val <= x"000000" & dmem_rd(23 downto 16);
                    when others => load_val <= x"000000" & dmem_rd(31 downto 24);
                end case;
            when others =>
                load_val <= dmem_rd;
        end case;
    end process load_proc;

    ---------------------------------------------------------------------------
    -- WB
    ---------------------------------------------------------------------------
    with mem_wb_wb_src select wb_result <=
        mem_wb_alu_out  when WB_ALU,
        mem_wb_mem_data when WB_MEM,
        mem_wb_pc4      when WB_PC4,
        mem_wb_alu_out  when others;

    ---------------------------------------------------------------------------
    -- Pipeline-Register (getaktet)
    ---------------------------------------------------------------------------
    pipe_proc: process (clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                pc              <= RESET_VECTOR;
                if_id_instr     <= (others => '0');
                if_id_pc4       <= (others => '0');
                id_ex_ctrl      <= CTRL_NOP;
                id_ex_pc4       <= (others => '0');
                id_ex_rs_val    <= (others => '0');
                id_ex_rt_val    <= (others => '0');
                id_ex_imm       <= (others => '0');
                id_ex_shamt     <= (others => '0');
                id_ex_rs        <= (others => '0');
                id_ex_rt        <= (others => '0');
                id_ex_rd        <= (others => '0');
                ex_mem_mem_read   <= '0';
                ex_mem_mem_write  <= '0';
                ex_mem_load_type  <= LD_NONE;
                ex_mem_store_type <= ST_NONE;
                ex_mem_wb_src     <= WB_ALU;
                ex_mem_reg_write  <= '0';
                ex_mem_write_reg  <= (others => '0');
                ex_mem_alu_out    <= (others => '0');
                ex_mem_rt_val     <= (others => '0');
                ex_mem_pc4        <= (others => '0');
                mem_wb_reg_write  <= '0';
                mem_wb_wb_src     <= WB_ALU;
                mem_wb_write_reg  <= (others => '0');
                mem_wb_alu_out    <= (others => '0');
                mem_wb_mem_data   <= (others => '0');
                mem_wb_pc4        <= (others => '0');
            else
                -- PC
                pc <= next_pc;

                -- IF/ID
                if stall = '1' then
                    null; -- halten
                elsif irq_take = '1' or branch_taken = '1' or jr_taken = '1' then
                    if_id_instr <= (others => '0'); -- Bubble
                    if_id_pc4   <= (others => '0');
                else
                    if_id_instr <= imem_rd;
                    if_id_pc4   <= pc_plus4;
                end if;

                -- ID/EX
                if stall = '1' or irq_take = '1' or branch_taken = '1' or jr_taken = '1' then
                    id_ex_ctrl <= CTRL_NOP; -- Bubble
                else
                    id_ex_ctrl   <= id_ctrl;
                    id_ex_pc4    <= if_id_pc4;
                    id_ex_rs_val <= reg_rs;
                    id_ex_rt_val <= reg_rt;
                    id_ex_imm    <= imm_ext;
                    id_ex_shamt  <= id_shamt;
                    id_ex_rs     <= id_rs;
                    id_ex_rt     <= id_rt;
                    id_ex_rd     <= id_rd;
                end if;

                -- EX/MEM
                ex_mem_mem_read   <= id_ex_ctrl.mem_read and id_ex_ctrl.valid;
                ex_mem_mem_write  <= id_ex_ctrl.mem_write and id_ex_ctrl.valid;
                ex_mem_load_type  <= id_ex_ctrl.load_type;
                ex_mem_store_type <= id_ex_ctrl.store_type;
                ex_mem_wb_src     <= id_ex_ctrl.wb_src;
                ex_mem_reg_write  <= id_ex_ctrl.reg_write and id_ex_ctrl.valid;
                ex_mem_write_reg  <= id_ex_rd when id_ex_ctrl.reg_dst = '1'
                      else "11111" when id_ex_ctrl.link = '1'
                      else id_ex_rt;
                ex_mem_alu_out    <= alu_out;
                ex_mem_rt_val     <= fwd_b;
                ex_mem_pc4        <= id_ex_pc4;

                -- MEM/WB
                mem_wb_reg_write <= ex_mem_reg_write;
                mem_wb_wb_src    <= ex_mem_wb_src;
                mem_wb_write_reg <= ex_mem_write_reg;
                mem_wb_alu_out   <= ex_mem_alu_out;
                mem_wb_mem_data  <= load_val;
                mem_wb_pc4       <= ex_mem_pc4;
            end if;
        end if;
    end process pipe_proc;

end architecture rtl;
