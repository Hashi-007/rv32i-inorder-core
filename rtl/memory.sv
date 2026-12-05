module memory (
    input  logic         run,
    input  logic [210:0] ex_mem_q,

    // Data memory request
    output logic         dmem_valid,
    output logic [ 31:0] dmem_addr,
    output logic [  3:0] dmem_wstrb,
    output logic [ 31:0] dmem_wdata,

    // Data memory response
    input  logic         dmem_ready,
    input  logic         dmem_err,
    input  logic [ 31:0] dmem_rdata,

    // Candidate for the MEM/WB register
    output logic [205:0] mem_wb_d
);

    import pipeline_types_pkg::ex_mem_entry_t;
    import pipeline_types_pkg::mem_wb_entry_t;

    ex_mem_entry_t ex_mem_entry;
    assign ex_mem_entry = ex_mem_q;

    mem_wb_entry_t mem_wb_entry;
    assign mem_wb_d = mem_wb_entry;

    logic       mem_access, dmem_done;
    logic [1:0] byte_offset;
    logic [4:0] byte_shift;

    logic        store_request;
    logic [3:0]  store_mask;
    logic [31:0] store_value;

    logic [31:0] load_shifted, load_value;


    assign mem_access  = ex_mem_entry.mem_read || ex_mem_entry.mem_write;
    assign byte_offset = ex_mem_entry.alu_result[1:0];
    assign byte_shift  = {byte_offset, 3'b000};

    assign dmem_valid = run && ex_mem_entry.valid && !ex_mem_entry.fault && mem_access;
    assign dmem_addr  = dmem_valid ? {ex_mem_entry.alu_result[31:2], 2'b00} : 32'd0; 
    assign dmem_done  = dmem_valid && dmem_ready; 

    always_comb begin
        case (ex_mem_entry.mem_size)
            2'b00: begin
                store_mask  = 4'b0001 << byte_offset;
                store_value = {24'd0, ex_mem_entry.store_data[7:0]} << byte_shift;
            end 

            2'b01: begin
                store_mask  = 4'b0011 << byte_offset;
                store_value = {16'd0, ex_mem_entry.store_data[15:0]} << byte_shift;
            end

            2'b10: begin
                store_mask  = 4'b1111;
                store_value = ex_mem_entry.store_data;
            end
            default: begin
                store_mask  = 4'd0;
                store_value = 32'd0;
            end
        endcase
    end

    assign store_request = dmem_valid && ex_mem_entry.mem_write;
    assign dmem_wstrb    = store_request ? store_mask : 4'd0;
    assign dmem_wdata    = store_request ? store_value : 32'd0;

    assign load_shifted = dmem_rdata >> byte_shift;

    always_comb begin
        case (ex_mem_entry.mem_size)
            2'b00: load_value = ex_mem_entry.load_signed
                                ? {{24{load_shifted[7]}}, load_shifted[7:0]}
                                : {24'd0, load_shifted[7:0]};
            
            2'b01: load_value = ex_mem_entry.load_signed
                                ? {{16{load_shifted[15]}}, load_shifted[15:0]}
                                : {16'd0, load_shifted[15:0]};

            2'b10: load_value = dmem_rdata;
            default: load_value = 32'd0;
        endcase
    end

    logic entry_ready;
    assign entry_ready = run && ex_mem_entry.valid && 
                         (ex_mem_entry.fault || !mem_access || dmem_done);

    always_comb begin
        mem_wb_entry = '0;

        if (entry_ready) begin
            mem_wb_entry.valid = 1'b1;
            mem_wb_entry.pc    = ex_mem_entry.pc;
            mem_wb_entry.instr = ex_mem_entry.instr;

            if (ex_mem_entry.fault) begin
                mem_wb_entry.fault       = 1'b1;
                mem_wb_entry.fault_cause = ex_mem_entry.fault_cause;
                mem_wb_entry.fault_value = ex_mem_entry.fault_value;
            end else if (dmem_done && dmem_err) begin
                mem_wb_entry.fault       = 1'b1;
                mem_wb_entry.fault_cause = ex_mem_entry.mem_write ? 4'd7 : 4'd5;
                mem_wb_entry.fault_value = ex_mem_entry.alu_result;
            end else begin
                mem_wb_entry.alu_result = ex_mem_entry.alu_result;
                mem_wb_entry.load_value = ex_mem_entry.mem_read ? load_value : 32'd0;
                mem_wb_entry.link_value = ex_mem_entry.link_value;
                mem_wb_entry.rd         = ex_mem_entry.rd;
                mem_wb_entry.reg_write  = ex_mem_entry.reg_write;
                mem_wb_entry.wb_sel     = ex_mem_entry.wb_sel;
            end
        end
    end

endmodule
