module fetch #(
    parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
    input logic clk,
    input logic rst_n,

    output logic        imem_valid,
    output logic [31:0] imem_addr,

    input logic         imem_ready,
    input logic         imem_err,
    input logic [31:0]  imem_rdata,

    input logic        redirect_fire,
    input logic [31:0] redirect_target,

    input logic take_fault,
    input logic halted,

    input  logic        id_pop,
    input  logic        if_id_valid,
    output logic        reply_available,
    output logic [65:0] if_id_d
);

    typedef struct packed {
        logic        valid;
        logic [31:0] pc;
        logic [31:0] instr;
        logic        fault;
    } fetch_entry_t;

    logic [31:0] desired_pc;
    logic [31:0] active_addr;
    logic active, discard;
    logic live;
    logic done;
    logic waiting, run, redirect, clear_q;
    logic pop, head_busy, put_h, put_s;
    logic h_next_v, room, launch;

    fetch_entry_t spare, reply, head_pick, spare_keep, spare_pick, spare_d;

    logic [31:0] seq_pc, next_pc;

    assign seq_pc = live ? active_addr + 32'd4 : desired_pc;
    assign next_pc = redirect ? redirect_target : seq_pc; 
    
    assign imem_addr = active_addr;
    assign imem_valid = active;
    assign done = rst_n && active && imem_ready;
    assign waiting = active && !done;
    assign run = rst_n && !take_fault && !halted;
    assign redirect = run && redirect_fire;
    assign clear_q = !run || redirect;
    assign reply_available = done && !discard;
    assign live = reply_available && !clear_q;
    assign pop = id_pop && if_id_valid && !clear_q;
    assign head_busy = pop ? spare.valid : if_id_valid;
    assign put_h = live && !head_busy;
    assign put_s = live && head_busy;
    assign head_pick = put_h ? reply : spare;
    assign if_id_d = clear_q ? '0 : head_pick;
    assign spare_keep = pop ? '0 : spare;
    assign spare_pick = put_s ? reply : spare_keep;
    assign spare_d = clear_q ? '0 : spare_pick;
    assign h_next_v = (clear_q || pop || put_h) ? if_id_d[65] : if_id_valid;
    assign room = !(h_next_v && spare_d.valid);
    assign launch = run && !waiting && room;


    assign reply.valid = live;
    assign reply.pc    = active_addr;
    assign reply.instr = imem_rdata;
    assign reply.fault = imem_err;
    

    always @(posedge clk) begin
        spare <= spare_d;

        if (!rst_n) begin
            desired_pc <= RESET_PC;
            active     <= 1'b0;
            discard    <= 1'b0;
        end else begin
            desired_pc <= next_pc;
            active <= waiting || launch;

            if (done) begin
                discard <= 1'b0;
            end
            if (launch) begin
                active_addr <= next_pc;
                active <= 1'b1;
            end
            if (waiting && (discard || clear_q)) begin
                discard <= 1'b1;
            end
        end

    end


endmodule
