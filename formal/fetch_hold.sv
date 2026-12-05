module fetch_hold (
    input logic        clk,
    input logic        rst_n,

    input logic        imem_ready,
    input logic        imem_err,
    input logic [31:0] imem_rdata,

    input logic        redirect_fire,
    input logic [31:0] redirect_target,
    input logic        take_fault,
    input logic        halted,

    input logic        id_pop,
    input logic        if_id_valid
);

    logic        imem_valid;
    logic [31:0] imem_addr;

    fetch dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .imem_valid      (imem_valid),
        .imem_addr       (imem_addr),
        .imem_ready      (imem_ready),
        .imem_err        (imem_err),
        .imem_rdata      (imem_rdata),
        .redirect_fire   (redirect_fire),
        .redirect_target (redirect_target),
        .take_fault      (take_fault),
        .halted          (halted),
        .id_pop          (id_pop),
        .if_id_valid     (if_id_valid),
        .reply_available (),
        .if_id_d         ()
    );

    logic past_valid = 1'b0;

    always @(posedge clk) begin
        past_valid <= 1'b1;

        if (!past_valid)
            assume (!rst_n);

        if (past_valid && rst_n &&
            $past(rst_n && imem_valid && !imem_ready)) begin
            assert (imem_valid);
            assert (imem_addr == $past(imem_addr));
        end
    end

endmodule
