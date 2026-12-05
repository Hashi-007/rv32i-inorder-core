module writeback (
    input  logic         rst_n,
    input  logic         halted,
    input  logic [205:0] mem_wb_q,

    // Register-file write and forwarding
    output logic         wb_we,
    output logic [  4:0] wb_rd,
    output logic [ 31:0] wb_wdata,

    // Fault event for core control
    output logic         take_fault,

    // Retirement trace
    output logic         retire_valid,
    output logic [ 31:0] retire_pc,
    output logic [ 31:0] retire_instruction,
    output logic         retire_rd_we,
    output logic [  4:0] retire_rd,
    output logic [ 31:0] retire_rd_data
);

    import pipeline_types_pkg::mem_wb_entry_t;

    mem_wb_entry_t mem_wb_entry;
    assign mem_wb_entry = mem_wb_q;

    logic wb_active;
    logic [31:0] wb_selected_value;

    always_comb begin
        case (mem_wb_entry.wb_sel)
            2'b00: wb_selected_value = mem_wb_entry.alu_result;
            2'b01: wb_selected_value = mem_wb_entry.load_value;
            2'b10: wb_selected_value = mem_wb_entry.link_value;
            default: wb_selected_value = 32'd0;
        endcase
    end

    assign wb_active    = rst_n && !halted && mem_wb_entry.valid;
    assign take_fault   = wb_active && mem_wb_entry.fault;
    assign retire_valid = wb_active && !mem_wb_entry.fault;

    assign wb_we = retire_valid && mem_wb_entry.reg_write && (mem_wb_entry.rd != 5'd0);

    assign wb_rd    = wb_we ? mem_wb_entry.rd : 32'd0;
    assign wb_wdata = wb_we ? wb_selected_value : 32'd0;  

    assign retire_pc          = retire_valid ? mem_wb_entry.pc : 32'd0;
    assign retire_instruction = retire_valid ? mem_wb_entry.instr : 32'd0;
    assign retire_rd_we       = wb_we;
    assign retire_rd          = wb_rd;
    assign retire_rd_data     = wb_wdata; 

endmodule
