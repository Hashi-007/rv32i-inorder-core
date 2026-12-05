module decode (
    input logic clk,
    input logic rst_n,

    input logic [65:0] if_id_q,

    input logic        wb_we,
    input logic [4:0]  wb_rd,
    input logic [31:0] wb_wdata,

    output logic [233:0] id_ex_d
);

    import pipeline_types_pkg::id_ex_entry_t;

    id_ex_entry_t id_ex_entry;

    assign id_ex_d = id_ex_entry;

    logic [31:0] instruction;
    logic [31:0] rf_rs1_data, rf_rs2_data;
    logic [31:0] rs1_data, rs2_data;
    logic [4:0] rs1_idx, rs2_idx, rd_idx;
    logic [2:0] funct3;
    logic [6:0] funct7;
    logic wb_ok;
    logic wb_hit1, wb_hit2;
    logic [31:0] selected_rs1, selected_rs2;

    assign wb_ok = wb_we && rst_n && (wb_rd !== 5'd0);
    assign wb_hit1 = wb_ok && (wb_rd == rs1_idx);
    assign wb_hit2 = wb_ok && (wb_rd == rs2_idx);
    assign selected_rs1 = wb_hit1 ? wb_wdata : rf_rs1_data;
    assign selected_rs2 = wb_hit2 ? wb_wdata : rf_rs2_data;

    assign instruction = if_id_q[32:1];

    regfile regfile (
        .clk(clk),
        .rst_n(rst_n),

        .rs1(rs1_idx),
        .rs2(rs2_idx),
        .rs1_data(rf_rs1_data),
        .rs2_data(rf_rs2_data),

        .wb_we(wb_we),
        .wb_rd(wb_rd),
        .wb_wdata(wb_wdata)
    );

    always_comb begin
        id_ex_entry = '0;

        rs1_idx = instruction[19:15];
        rs2_idx = instruction[24:20];
        rd_idx  = instruction[11:7];
        funct3  = instruction[14:12];
        funct7  = instruction[31:25];

        if (if_id_q[65] && !if_id_q[0]) begin
            case (instruction[6:0])
                7'b0110011: if (funct7 == 7'b0000000 ||
                                (funct7 == 7'b0100000 &&
                                 (funct3 == 3'b000 || funct3 == 3'b101))) begin

                    id_ex_entry.flow_class  = 2'b00;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.load_signed = 1'b0;
                    id_ex_entry.uses_rs1    = 1'b1;
                    id_ex_entry.uses_rs2    = 1'b1;
                    id_ex_entry.rs1         = rs1_idx;
                    id_ex_entry.rs2         = rs2_idx;
                    id_ex_entry.rd          = rd_idx;
                    id_ex_entry.rs1_data    = selected_rs1;
                    id_ex_entry.rs2_data    = selected_rs2;
                    id_ex_entry.alu_a_sel   = 1'b0;
                    id_ex_entry.alu_b_sel   = 1'b0;
                    id_ex_entry.wb_sel      = 2'b00;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.mem_write   = 1'b0;
                    id_ex_entry.imm         = '0;

                    case (funct3)
                        3'b000: begin
                            if (funct7 == 7'b0000000) begin
                                id_ex_entry.alu_op = 4'd0;
                                id_ex_entry.reg_write   = 1'b1;
                                id_ex_entry.valid       = 1'b1;

                            end else if (funct7 == 7'b0100000) begin
                                id_ex_entry.alu_op = 4'd1;
                                id_ex_entry.reg_write   = 1'b1;
                                id_ex_entry.valid       = 1'b1;

                            end
                        end

                        3'b001: begin
                            id_ex_entry.alu_op = 4'd5;
                            id_ex_entry.reg_write   = 1'b1;
                            id_ex_entry.valid       = 1'b1;

                        end

                        3'b010: begin
                            id_ex_entry.alu_op = 4'd8;
                            id_ex_entry.reg_write   = 1'b1;
                            id_ex_entry.valid       = 1'b1;

                        end

                        3'b011: begin
                            id_ex_entry.alu_op = 4'd9;
                            id_ex_entry.reg_write   = 1'b1;
                            id_ex_entry.valid       = 1'b1;

                        end

                        3'b100: begin
                            id_ex_entry.alu_op = 4'd4;
                            id_ex_entry.reg_write   = 1'b1;
                            id_ex_entry.valid       = 1'b1;

                        end

                        3'b101: begin
                            if (funct7 == 7'b0000000) begin
                                id_ex_entry.alu_op = 4'd6;
                                id_ex_entry.reg_write   = 1'b1;
                                id_ex_entry.valid       = 1'b1;

                            end else if (funct7 == 7'b0100000) begin
                                id_ex_entry.alu_op = 4'd7;
                                id_ex_entry.reg_write   = 1'b1;
                                id_ex_entry.valid       = 1'b1;

                            end
                        end

                        3'b110: begin
                            id_ex_entry.alu_op = 4'd3;
                            id_ex_entry.reg_write   = 1'b1;
                            id_ex_entry.valid       = 1'b1;

                        end

                        3'b111: begin
                            id_ex_entry.alu_op = 4'd2;
                            id_ex_entry.reg_write   = 1'b1;
                            id_ex_entry.valid       = 1'b1;

                        end
                        default: ;
                    endcase


                end
                7'b0010011: begin
                    id_ex_entry.flow_class  = 2'b00;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.load_signed = 1'b0;
                    id_ex_entry.uses_rs1    = 1'b1;
                    id_ex_entry.uses_rs2    = 1'b0;
                    id_ex_entry.rs1         = rs1_idx;
                    id_ex_entry.rd          = rd_idx;
                    id_ex_entry.rs1_data    = selected_rs1;
                    id_ex_entry.alu_a_sel   = 1'b0;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.wb_sel      = 2'b00;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.mem_write   = 1'b0;

                    case (funct3)
                        3'b000: begin
                            id_ex_entry.alu_op = 4'd0;
                            id_ex_entry.imm = {{20{instruction[31]}}, instruction[31:20]};
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b001: begin
                            if (funct7 == 7'd0) begin
                                id_ex_entry.alu_op = 4'd5;
                                id_ex_entry.imm = {27'b0, instruction[24:20]};
                                id_ex_entry.valid       = 1'b1;
                            end
                        end

                        3'b010: begin
                            id_ex_entry.alu_op = 4'd8;
                            id_ex_entry.imm = {{20{instruction[31]}}, instruction[31:20]};
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b011: begin
                            id_ex_entry.alu_op = 4'd9;
                            id_ex_entry.imm = {{20{instruction[31]}}, instruction[31:20]};
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b100: begin
                            id_ex_entry.alu_op = 4'd4;
                            id_ex_entry.imm = {{20{instruction[31]}}, instruction[31:20]};
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b101: begin
                            if (funct7 == 7'b0000000) begin
                                id_ex_entry.alu_op = 4'd6;
                                id_ex_entry.imm = {27'b0, instruction[24:20]};
                                id_ex_entry.valid       = 1'b1;
                            end else if (funct7 == 7'b0100000) begin
                                id_ex_entry.alu_op = 4'd7;
                                id_ex_entry.imm = {27'b0, instruction[24:20]};
                                id_ex_entry.valid       = 1'b1;
                            end
                        end

                        3'b110: begin
                            id_ex_entry.alu_op = 4'd3;
                            id_ex_entry.imm = {{20{instruction[31]}}, instruction[31:20]};
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b111: begin
                            id_ex_entry.alu_op = 4'd2;
                            id_ex_entry.imm = {{20{instruction[31]}}, instruction[31:20]};
                            id_ex_entry.valid       = 1'b1;
                        end
                        default: ;
                    endcase

                    id_ex_entry.reg_write = id_ex_entry.valid;

                end

                7'b0110111: begin
                    id_ex_entry.flow_class  = 2'b00;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.load_signed = 1'b0;
                    id_ex_entry.uses_rs1    = 1'b0;
                    id_ex_entry.uses_rs2    = 1'b0;
                    id_ex_entry.rd          = rd_idx;
                    id_ex_entry.alu_a_sel   = 1'b0;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.wb_sel      = 2'b00;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.mem_write   = 1'b0;
                    id_ex_entry.imm         = {instruction[31:12], 12'b0};
                    id_ex_entry.valid       = 1'b1;
                    id_ex_entry.reg_write   = 1'b1;
                    id_ex_entry.alu_op      = 4'd10;
                end

                7'b0010111: begin
                    id_ex_entry.flow_class  = 2'b00;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.load_signed = 1'b0;
                    id_ex_entry.uses_rs1    = 1'b0;
                    id_ex_entry.uses_rs2    = 1'b0;
                    id_ex_entry.rd          = rd_idx;
                    id_ex_entry.alu_a_sel   = 1'b1;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.wb_sel      = 2'b00;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.mem_write   = 1'b0;
                    id_ex_entry.imm         = {instruction[31:12], 12'b0};
                    id_ex_entry.valid       = 1'b1;
                    id_ex_entry.reg_write   = 1'b1;
                    id_ex_entry.alu_op      = 4'd0;
                end

                7'b0000011: begin
                    id_ex_entry.flow_class  = 2'b00;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.uses_rs1    = 1'b1;
                    id_ex_entry.uses_rs2    = 1'b0;
                    id_ex_entry.rs1         = rs1_idx;
                    id_ex_entry.rd          = rd_idx;
                    id_ex_entry.rs1_data    = selected_rs1;
                    id_ex_entry.alu_a_sel   = 1'b0;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.wb_sel      = 2'b01;
                    id_ex_entry.mem_write   = 1'b0;
                    id_ex_entry.imm         = {{20{instruction[31]}}, instruction[31:20]};
                    id_ex_entry.alu_op      = 4'd0;

                    case (funct3)
                        3'b000: begin
                            id_ex_entry.mem_size    = 2'b00;
                            id_ex_entry.load_signed = 1'b1;
                            id_ex_entry.valid       = 1'b1;
                        end 

                        3'b001: begin
                            id_ex_entry.mem_size    = 2'b01;
                            id_ex_entry.load_signed = 1'b1;
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b010: begin
                            id_ex_entry.mem_size    = 2'b10;
                            id_ex_entry.load_signed = 1'b0;
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b100: begin
                            id_ex_entry.mem_size    = 2'b00;
                            id_ex_entry.load_signed = 1'b0;
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b101: begin
                            id_ex_entry.mem_size    = 2'b01;
                            id_ex_entry.load_signed = 1'b0;
                            id_ex_entry.valid       = 1'b1;
                        end
                        default: ;
                    endcase

                    id_ex_entry.mem_read  = id_ex_entry.valid;
                    id_ex_entry.reg_write = id_ex_entry.valid;
                end

                7'b0100011: begin
                    id_ex_entry.flow_class  = 2'b00;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.uses_rs1    = 1'b1;
                    id_ex_entry.uses_rs2    = 1'b1;
                    id_ex_entry.rs1         = rs1_idx;
                    id_ex_entry.rs2         = rs2_idx;
                    id_ex_entry.rs1_data    = selected_rs1;
                    id_ex_entry.rs2_data    = selected_rs2;
                    id_ex_entry.alu_a_sel   = 1'b0;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.imm         = {{20{instruction[31]}}, instruction[31:25], instruction[11:7]};
                    id_ex_entry.reg_write   = 1'b0;
                    id_ex_entry.alu_op      = 4'd0;
                    id_ex_entry.load_signed = 1'b0;

                    case (funct3)
                        3'b000: begin
                            id_ex_entry.mem_size    = 2'b00;
                            id_ex_entry.valid       = 1'b1;
                        end 

                        3'b001: begin
                            id_ex_entry.mem_size    = 2'b01;
                            id_ex_entry.valid       = 1'b1;
                        end

                        3'b010: begin
                            id_ex_entry.mem_size    = 2'b10;
                            id_ex_entry.valid       = 1'b1;
                        end
                        default: ;
                    endcase

                    id_ex_entry.mem_write = id_ex_entry.valid;
                end

                7'b1100011: begin
                    id_ex_entry.flow_class  = 2'b01;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.uses_rs1    = 1'b1;
                    id_ex_entry.uses_rs2    = 1'b1;
                    id_ex_entry.rs1         = rs1_idx;
                    id_ex_entry.rs2         = rs2_idx;
                    id_ex_entry.rs1_data    = selected_rs1;
                    id_ex_entry.rs2_data    = selected_rs2;
                    id_ex_entry.alu_a_sel   = 1'b1;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.imm         = {{19{instruction[31]}}, instruction[31], instruction[7], instruction[30:25], instruction[11:8], 1'b0};
                    id_ex_entry.reg_write   = 1'b0;
                    id_ex_entry.alu_op      = 4'd0;
                    id_ex_entry.load_signed = 1'b0;

                    case (funct3)
                        3'b000: begin
                            id_ex_entry.branch_cond    = 3'b000;
                            id_ex_entry.valid          = 1'b1;
                        end 

                        3'b001: begin
                            id_ex_entry.branch_cond    = 3'b001;
                            id_ex_entry.valid          = 1'b1;
                        end

                        3'b100: begin
                            id_ex_entry.branch_cond    = 3'b100;
                            id_ex_entry.valid          = 1'b1;
                        end

                        3'b101: begin
                            id_ex_entry.branch_cond    = 3'b101;
                            id_ex_entry.valid          = 1'b1;
                        end

                        3'b110: begin
                            id_ex_entry.branch_cond    = 3'b110;
                            id_ex_entry.valid          = 1'b1;
                        end

                        3'b111: begin
                            id_ex_entry.branch_cond    = 3'b111;
                            id_ex_entry.valid          = 1'b1;
                        end
                        default: ;
                    endcase
                end

                7'b1101111: begin
                    id_ex_entry.flow_class  = 2'b10;
                    id_ex_entry.branch_cond = 3'b000;
                    id_ex_entry.uses_rs1    = 1'b0;
                    id_ex_entry.uses_rs2    = 1'b0;
                    id_ex_entry.alu_a_sel   = 1'b1;
                    id_ex_entry.alu_b_sel   = 1'b1;
                    id_ex_entry.mem_read    = 1'b0;
                    id_ex_entry.imm         = {{11{instruction[31]}}, instruction[31], instruction[19:12], instruction[20], instruction[30:21], 1'b0};
                    id_ex_entry.alu_op      = 4'd0;
                    id_ex_entry.load_signed = 1'b0;
                    id_ex_entry.rd          = rd_idx;
                    id_ex_entry.wb_sel      = 2'b10;
                    id_ex_entry.valid       = 1'b1;
                    id_ex_entry.reg_write   = id_ex_entry.valid;
                end

                7'b1100111: begin
                    if (funct3 == 3'b000) begin
                        id_ex_entry.flow_class  = 2'b11;
                        id_ex_entry.branch_cond = 3'b000;
                        id_ex_entry.uses_rs1    = 1'b1;
                        id_ex_entry.rs1         = rs1_idx;
                        id_ex_entry.rs1_data    = selected_rs1;
                        id_ex_entry.uses_rs2    = 1'b0;
                        id_ex_entry.alu_a_sel   = 1'b0;
                        id_ex_entry.alu_b_sel   = 1'b1;
                        id_ex_entry.mem_read    = 1'b0;
                        id_ex_entry.imm         = {{20{instruction[31]}}, instruction[31:20]};
                        id_ex_entry.alu_op      = 4'd0;
                        id_ex_entry.load_signed = 1'b0;
                        id_ex_entry.rd          = rd_idx;
                        id_ex_entry.wb_sel      = 2'b10;
                        id_ex_entry.valid       = 1'b1;
                        id_ex_entry.reg_write   = id_ex_entry.valid;
                    end
                end
                7'b0001111: begin
                    if (funct3 == 3'b000) begin
                        id_ex_entry.valid = 1'b1;
                    end
                end
                7'b1110011: begin
                    case (instruction)
                        32'h0000_0073: begin
                            id_ex_entry.valid       = 1'b1;
                            id_ex_entry.fault_cause = 4'd11;
                        end
                        32'h0010_0073: begin
                            id_ex_entry.valid       = 1'b1;
                            id_ex_entry.fault_cause = 4'd3;
                        end
                        default: ;
                    endcase

                    id_ex_entry.fault = id_ex_entry.valid;
                end
                default: ;
            endcase

            if (!id_ex_entry.valid) begin
                id_ex_entry = '0;
                id_ex_entry.valid       = 1'b1;
                id_ex_entry.fault       = 1'b1;
                id_ex_entry.fault_cause = 4'd2;
                id_ex_entry.fault_value = instruction;
            end

            id_ex_entry.pc    = if_id_q[64:33];
            id_ex_entry.instr = instruction;
        end else if (if_id_q[65] && if_id_q[0]) begin
            id_ex_entry.valid       = 1'b1;
            id_ex_entry.fault       = 1'b1;
            id_ex_entry.fault_cause = 4'd1;
            id_ex_entry.pc          = if_id_q[64:33];
            id_ex_entry.fault_value = if_id_q[64:33];
        end
    end

endmodule
