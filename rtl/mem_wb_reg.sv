module mem_wb_reg (
    input  logic         clk,
    input  logic         rst_n,
    input  logic [205:0] d,
    input  logic         we,
    output logic [205:0] q
);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            q <= '0;
        end else if (we) begin
            q <= d;
        end
    end

endmodule
