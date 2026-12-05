module shared_ram #(
    parameter int ADDR_BITS = 16
) (
    input  logic        clk,
    input  logic        rst_n,

    // Instruction port
    input  logic        imem_valid,
    input  logic [31:0] imem_addr,
    output logic        imem_ready,
    output logic        imem_err,
    output logic [31:0] imem_rdata,

    // Data port
    input  logic        dmem_valid,
    input  logic [31:0] dmem_addr,
    input  logic [ 3:0] dmem_wstrb,
    input  logic [31:0] dmem_wdata,
    output logic        dmem_ready,
    output logic        dmem_err,
    output logic [31:0] dmem_rdata
);

    localparam int WORD_COUNT = 1 << (ADDR_BITS - 2);
    logic [31:0] memory [WORD_COUNT-1:0];

    logic imem_addr_ok;
    logic dmem_addr_ok;

    assign imem_addr_ok = (imem_addr[31:ADDR_BITS] == '0) && (imem_addr[1:0] == 2'b00);

    assign imem_ready = rst_n && imem_valid;
    assign imem_err   = imem_ready && !imem_addr_ok;
    assign imem_rdata = (imem_ready && imem_addr_ok) ? memory[imem_addr[ADDR_BITS-1:2]] : 32'd0;

    assign dmem_addr_ok = (dmem_addr[31:ADDR_BITS] == '0) && (dmem_addr[1:0] == 2'b00);

    assign dmem_ready = rst_n && dmem_valid;
    assign dmem_err   = dmem_ready && !dmem_addr_ok;
    assign dmem_rdata = (dmem_ready && dmem_addr_ok && (dmem_wstrb == 4'b0000))
                       ? memory[dmem_addr[ADDR_BITS-1:2]] : 32'd0;

    always @(posedge clk) begin
        if (dmem_valid && dmem_ready && dmem_addr_ok) begin
            if (dmem_wstrb[0])
                memory[dmem_addr[ADDR_BITS-1:2]][7:0] <= dmem_wdata[7:0];
            if (dmem_wstrb[1])
                memory[dmem_addr[ADDR_BITS-1:2]][15:8] <= dmem_wdata[15:8];
            if (dmem_wstrb[2])
                memory[dmem_addr[ADDR_BITS-1:2]][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3])
                memory[dmem_addr[ADDR_BITS-1:2]][31:24] <= dmem_wdata[31:24];
        end
    end

endmodule
