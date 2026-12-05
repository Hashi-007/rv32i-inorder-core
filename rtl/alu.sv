module alu (
    input  logic [31:0] alu_a,
    input  logic [31:0] alu_b,
    input  logic [ 3:0] alu_op,
    output logic [31:0] alu_result
);

    always_comb begin
        case (alu_op)
            4'd0: alu_result = alu_a + alu_b;
            4'd1: alu_result = alu_a - alu_b;
            4'd2: alu_result = alu_a & alu_b; 
            4'd3: alu_result = alu_a | alu_b;
            4'd4: alu_result = alu_a ^ alu_b;
            4'd5: alu_result = alu_a << alu_b[4:0];
            4'd6: alu_result = alu_a >> alu_b[4:0];
            4'd7: alu_result = $signed(alu_a) >>> alu_b[4:0];
            4'd8: alu_result = {31'b0, ($signed(alu_a) < $signed(alu_b))};
            4'd9: alu_result = {31'b0, ($unsigned(alu_a) < $unsigned(alu_b))};
            4'd10: alu_result = alu_b;
            default: alu_result = 32'd0;
        endcase
    end

endmodule
