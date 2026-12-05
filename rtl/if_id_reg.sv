module if_id_reg (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [65:0] d,
    input  logic        we,
    output logic [65:0] q
);

    always_ff @(posedge clk) begin 
        if (!rst_n) begin
            q <= '0;
        end else begin
            if (we) begin
                q <= d;
            end
        end
    end
endmodule
