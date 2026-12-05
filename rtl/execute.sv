import pipeline_types_pkg::id_ex_entry_t;
import pipeline_types_pkg::ex_mem_entry_t;

module execute (
    input  logic [233:0] id_ex_q,

    // EX/MEM forwarding source
    input  logic [31:0] ex_mem_forward_data,
    input  logic [ 4:0] ex_mem_rd,
    input  logic        ex_mem_writes_rd,
    input  logic        ex_mem_forward_ready,

    // MEM/WB forwarding source
    input  logic [31:0] wb_wdata,
    input  logic [ 4:0] wb_rd,
    input  logic        wb_we,

    output logic [210:0] ex_mem_d,

    // The core fires the redirect when the EX entry advances.
    output logic        redirect_req,
    output logic [31:0] redirect_target,

    // Forwarded operands the core can save if ID/EX holds its entry.
    output logic        rs1_refresh_valid,
    output logic [31:0] rs1_refresh_data,
    output logic        rs2_refresh_valid,
    output logic [31:0] rs2_refresh_data
);

    ex_mem_entry_t ex_mem_entry;
    assign ex_mem_d = ex_mem_entry;

    id_ex_entry_t id_ex_entry;
    assign id_ex_entry = id_ex_q;

    logic [31:0] alu_a, alu_b, alu_result;

    logic        live;
    logic        rs1_active, rs2_active;
    logic        rs1_ex_mem_match, rs2_ex_mem_match;
    logic        rs1_wb_match, rs2_wb_match;
    logic        rs1_use_ex_mem, rs2_use_ex_mem;
    logic        rs1_use_wb, rs2_use_wb;
    logic        rs1_pending, rs2_pending;
    logic [31:0] rs1_value, rs2_value;

    logic        operands_pending, ready_live;
    logic        cmp_eq, cmp_lt_signed, cmp_lt_unsigned;
    logic        take_target, target_bad;
    logic        mem_access, data_misaligned, data_bad, new_fault;
    logic [31:0] pc_plus_4, target;

    assign live = id_ex_entry.valid && !id_ex_entry.fault;

    assign rs1_active = live && id_ex_entry.uses_rs1 && (id_ex_entry.rs1 != 5'd0);
    assign rs2_active = live && id_ex_entry.uses_rs2 && (id_ex_entry.rs2 != 5'd0);

    assign rs1_ex_mem_match = rs1_active && ex_mem_writes_rd && (ex_mem_rd == id_ex_entry.rs1);
    assign rs2_ex_mem_match = rs2_active && ex_mem_writes_rd && (ex_mem_rd == id_ex_entry.rs2);

    assign rs1_wb_match = rs1_active && wb_we && (wb_rd == id_ex_entry.rs1);
    assign rs2_wb_match = rs2_active && wb_we && (wb_rd == id_ex_entry.rs2);

    assign rs1_use_ex_mem = rs1_ex_mem_match && ex_mem_forward_ready;
    assign rs2_use_ex_mem = rs2_ex_mem_match && ex_mem_forward_ready;

    assign rs1_use_wb = !rs1_ex_mem_match && rs1_wb_match;
    assign rs2_use_wb = !rs2_ex_mem_match && rs2_wb_match;

    assign rs1_pending = rs1_ex_mem_match && !ex_mem_forward_ready;
    assign rs2_pending = rs2_ex_mem_match && !ex_mem_forward_ready;

    assign rs1_value = (!rs1_active || rs1_pending) ? 32'd0  : 
                        rs1_use_ex_mem ? ex_mem_forward_data :
                        rs1_use_wb     ? wb_wdata : 
                                         id_ex_entry.rs1_data;

    assign rs2_value = (!rs2_active || rs2_pending) ? 32'd0  : 
                        rs2_use_ex_mem ? ex_mem_forward_data :
                        rs2_use_wb     ? wb_wdata : 
                                         id_ex_entry.rs2_data;


    assign rs1_refresh_valid = rs1_use_ex_mem || rs1_use_wb;
    assign rs2_refresh_valid = rs2_use_ex_mem || rs2_use_wb;
    assign rs1_refresh_data  = rs1_refresh_valid ? rs1_value : 32'd0;
    assign rs2_refresh_data  = rs2_refresh_valid ? rs2_value : 32'd0;
    assign operands_pending  = rs1_pending || rs2_pending;
    assign ready_live        = live && !operands_pending;

    assign alu_a = id_ex_entry.alu_a_sel ? id_ex_entry.pc  : rs1_value;
    assign alu_b = id_ex_entry.alu_b_sel ? id_ex_entry.imm : rs2_value;

    alu alu (
        .alu_a(alu_a),
        .alu_b(alu_b),
        .alu_op(id_ex_entry.alu_op),
        .alu_result(alu_result)
    );

    assign cmp_eq          = (rs1_value == rs2_value);
    assign cmp_lt_signed   = ($signed(rs1_value) < $signed(rs2_value));
    assign cmp_lt_unsigned = ($unsigned(rs1_value) < $unsigned(rs2_value));
    assign pc_plus_4       = id_ex_entry.pc + 32'd4;

    always_comb begin
        case (id_ex_entry.flow_class)
            2'b01: begin
                case (id_ex_entry.branch_cond)
                    3'b000: take_target = cmp_eq;           // BEQ
                    3'b001: take_target = !cmp_eq;          // BNE
                    3'b100: take_target = cmp_lt_signed;    // BLT
                    3'b101: take_target = !cmp_lt_signed;   // BGE
                    3'b110: take_target = cmp_lt_unsigned;  // BLTU
                    3'b111: take_target = !cmp_lt_unsigned; // BGEU
                    default: take_target = 1'b0;
                endcase
            end
            2'b10, 2'b11: take_target = 1'b1;                // JAL and JALR
            default:      take_target = 1'b0;
        endcase
    end

    assign target     = (id_ex_entry.flow_class == 2'b11) ? {alu_result[31:1], 1'b0} : alu_result;
    assign target_bad = ready_live && take_target && (target[1:0] != 2'b00);

    always_comb begin
        case (id_ex_entry.mem_size)
            2'b01:   data_misaligned = alu_result[0];
            2'b10:   data_misaligned = (alu_result[1:0] != 2'b00);
            default: data_misaligned = 1'b0;
        endcase
    end

    assign mem_access = id_ex_entry.mem_read || id_ex_entry.mem_write;
    assign data_bad   = ready_live && mem_access && data_misaligned;
    assign new_fault  = data_bad || target_bad;

    assign redirect_req    = ready_live && take_target && !new_fault;
    assign redirect_target = redirect_req ? target : 32'd0;

    always_comb begin 
        ex_mem_entry = '0;

        if (id_ex_entry.valid && id_ex_entry.fault) begin
            ex_mem_entry.valid       = 1'b1;
            ex_mem_entry.fault       = 1'b1;
            ex_mem_entry.fault_cause = id_ex_entry.fault_cause;
            ex_mem_entry.fault_value = id_ex_entry.fault_value;
            ex_mem_entry.pc          = id_ex_entry.pc;
            ex_mem_entry.instr       = id_ex_entry.instr;
        end else if (id_ex_entry.valid && !id_ex_entry.fault && operands_pending) begin
            
        end else if (new_fault) begin
            if (target_bad) begin
                ex_mem_entry.valid       = 1'b1;
                ex_mem_entry.fault       = 1'b1;
                ex_mem_entry.fault_cause = 4'd0;
                ex_mem_entry.fault_value = target;
                ex_mem_entry.pc          = id_ex_entry.pc;
                ex_mem_entry.instr       = id_ex_entry.instr;
            end else if (data_bad) begin
                if (id_ex_entry.mem_write) begin
                    ex_mem_entry.valid       = 1'b1;
                    ex_mem_entry.fault       = 1'b1;
                    ex_mem_entry.fault_cause = 4'd6;
                    ex_mem_entry.fault_value = alu_result;
                    ex_mem_entry.pc          = id_ex_entry.pc;
                    ex_mem_entry.instr       = id_ex_entry.instr;
                end else begin
                    ex_mem_entry.valid       = 1'b1;
                    ex_mem_entry.fault       = 1'b1;
                    ex_mem_entry.fault_cause = 4'd4;
                    ex_mem_entry.fault_value = alu_result;
                    ex_mem_entry.pc          = id_ex_entry.pc;
                    ex_mem_entry.instr       = id_ex_entry.instr;
                end
            end
        end else if (ready_live) begin
            ex_mem_entry.valid       = 1'b1;
            ex_mem_entry.pc          = id_ex_entry.pc;
            ex_mem_entry.instr       = id_ex_entry.instr;
            ex_mem_entry.alu_result  = alu_result;
            ex_mem_entry.store_data  = id_ex_entry.mem_write ? rs2_value : 32'd0;
            ex_mem_entry.link_value  = (id_ex_entry.wb_sel == 2'b10) ? pc_plus_4 : 32'd0;
            ex_mem_entry.rd          = id_ex_entry.rd;
            ex_mem_entry.reg_write   = id_ex_entry.reg_write;
            ex_mem_entry.wb_sel      = id_ex_entry.wb_sel;
            ex_mem_entry.mem_read    = id_ex_entry.mem_read;
            ex_mem_entry.mem_write   = id_ex_entry.mem_write;
            ex_mem_entry.mem_size    = id_ex_entry.mem_size;
            ex_mem_entry.load_signed = id_ex_entry.load_signed;
        end
    end

endmodule
