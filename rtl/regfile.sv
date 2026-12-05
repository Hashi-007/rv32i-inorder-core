module regfile (
    input  logic        clk,
    input  logic        rst_n,

    // Decode read ports
    input  logic [ 4:0] rs1,
    input  logic [ 4:0] rs2,
    output logic [31:0] rs1_data,
    output logic [31:0] rs2_data,

    // Writeback port
    input  logic        wb_we,
    input  logic [ 4:0] wb_rd,
    input  logic [31:0] wb_wdata
);

    (* ram_style = "distributed" *) logic [31:0] register [0:31];
    logic [31:1] written;
    logic        write_en;

    assign write_en = rst_n && wb_we && (wb_rd != 5'd0);
    assign rs1_data = ((rs1 == 5'd0) || !written[rs1]) ? 32'd0 : register[rs1];
    assign rs2_data = ((rs2 == 5'd0) || !written[rs2]) ? 32'd0 : register[rs2];

    // Write only the addressed word so Vivado can infer LUTRAM.
    always_ff @(posedge clk) begin
        if (write_en)
            register[wb_rd] <= wb_wdata;
    end

    // Mask old values until their first write after reset.
    always_ff @(posedge clk) begin
        if (!rst_n)
            written <= '0;
        else if (write_en)
            written[wb_rd] <= 1'b1;
    end

endmodule
