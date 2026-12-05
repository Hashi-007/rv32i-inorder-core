module rv32i_core #(
    parameter logic [31:0] RESET_PC = 32'h0000_0000
) (
    input  logic        clk,
    input  logic        rst_n,

    // Instruction memory
    output logic        imem_valid,
    output logic [31:0] imem_addr,
    input  logic        imem_ready,
    input  logic        imem_err,
    input  logic [31:0] imem_rdata,

    // Data memory
    output logic        dmem_valid,
    output logic [31:0] dmem_addr,
    output logic [ 3:0] dmem_wstrb,
    output logic [31:0] dmem_wdata,
    input  logic        dmem_ready,
    input  logic        dmem_err,
    input  logic [31:0] dmem_rdata,

    // Saved fault report
    output logic        fault_valid,
    output logic [ 3:0] fault_cause,
    output logic [31:0] fault_pc,
    output logic [31:0] fault_value,

    // Retirement trace
    output logic        retire_valid,
    output logic [31:0] retire_pc,
    output logic [31:0] retire_instruction,
    output logic        retire_rd_we,
    output logic [ 4:0] retire_rd,
    output logic [31:0] retire_rd_data
);
    import pipeline_types_pkg::ex_mem_entry_t;
    import pipeline_types_pkg::mem_wb_entry_t;
    import pipeline_types_pkg::id_ex_entry_t;

    logic [65:0] if_id_d;
    logic [65:0] if_id_q;
    logic        if_id_we;
    logic        fetch_reply_available;

    logic [233:0] id_ex_d;
    logic [233:0] id_ex_q;

    logic [210:0] ex_mem_d;
    logic [210:0] ex_mem_q;

    logic [205:0] mem_wb_d;
    logic [205:0] mem_wb_q;

    ex_mem_entry_t mem_entry;
    assign mem_entry = ex_mem_q;

    mem_wb_entry_t wb_entry;
    assign wb_entry = mem_wb_q;

    id_ex_entry_t ex_entry, decoded_entry;
    id_ex_entry_t refreshed_entry;
    assign ex_entry      = id_ex_q;
    assign decoded_entry = id_ex_d;

    logic        redirect_req;
    logic        redirect_fire;
    logic [31:0] redirect_target;

    logic        wb_we;
    logic [4:0]  wb_rd;
    logic [31:0] wb_wdata;

    logic [31:0] ex_mem_forward_data;
    logic [ 4:0] ex_mem_rd;
    logic        ex_mem_writes_rd;
    logic        ex_mem_forward_ready;

    logic        rs1_refresh_valid, rs2_refresh_valid;
    logic [31:0] rs1_refresh_data, rs2_refresh_data;

    logic take_fault;
    logic halted;
    logic run;
    logic mem_fire;
    logic ex_mem_room;
    logic ex_fire;
    logic id_load_wait;
    logic id_ex_room;
    logic id_can_fire;
    logic id_fire;
    logic id_ex_refresh;

    assign ex_mem_rd = mem_entry.rd;
    assign ex_mem_writes_rd = mem_entry.valid && !mem_entry.fault &&
                             mem_entry.reg_write && (mem_entry.rd != 5'd0);
    // Loads claim rd in EX/MEM and supply their result from Writeback.
    assign ex_mem_forward_ready = ex_mem_writes_rd && !mem_entry.mem_read;
    assign ex_mem_forward_data = ex_mem_forward_ready
                               ? ((mem_entry.wb_sel == 2'b10) ? mem_entry.link_value : mem_entry.alu_result)
                               : 32'd0;
    assign if_id_we = !run || redirect_fire || id_can_fire ||
                      (fetch_reply_available && !if_id_q[65]);

    

    fetch #(.RESET_PC(RESET_PC)) fetch (
        .clk(clk),
        .rst_n(rst_n),
        .imem_valid(imem_valid),
        .imem_addr(imem_addr),
        .imem_ready(imem_ready),
        .imem_err(imem_err),
        .imem_rdata(imem_rdata),
        .redirect_fire(redirect_fire),
        .redirect_target(redirect_target),
        .take_fault(take_fault),
        .halted(halted),
        .id_pop(id_fire),
        .if_id_valid(if_id_q[65]),
        .reply_available(fetch_reply_available),
        .if_id_d(if_id_d)
    );

    if_id_reg IF_ID (
        .clk(clk),
        .rst_n(rst_n),
        .d(if_id_d),
        .we(if_id_we),
        .q(if_id_q)
    );

    decode decode (
        .clk(clk),
        .rst_n(rst_n),
        .if_id_q(if_id_q),
        .wb_we(wb_we),
        .wb_rd(wb_rd),
        .wb_wdata(wb_wdata),
        .id_ex_d(id_ex_d)
    );

    assign id_ex_room = !ex_entry.valid || ex_fire;
    assign id_can_fire = run && if_id_q[65] && id_ex_room && !id_load_wait;
    assign id_fire = id_can_fire && !redirect_fire;
    assign id_ex_refresh = run && ex_entry.valid && !ex_fire &&
                           (rs1_refresh_valid || rs2_refresh_valid);

    always_comb begin
        refreshed_entry = ex_entry;
        if (rs1_refresh_valid)
            refreshed_entry.rs1_data = rs1_refresh_data;
        if (rs2_refresh_valid)
            refreshed_entry.rs2_data = rs2_refresh_data;
    end

    id_ex_reg ID_EX (
        .clk(clk),
        .rst_n(rst_n),
        .d(id_fire ? id_ex_d : (id_ex_refresh ? refreshed_entry : '0)),
        .we(id_fire || ex_fire || take_fault || id_ex_refresh),
        .q(id_ex_q)
    );

    

    execute execute (
        .id_ex_q(id_ex_q),
        .ex_mem_forward_data(ex_mem_forward_data),
        .ex_mem_rd(ex_mem_rd),
        .ex_mem_writes_rd(ex_mem_writes_rd),
        .ex_mem_forward_ready(ex_mem_forward_ready),
        .wb_wdata(wb_wdata),
        .wb_rd(wb_rd),
        .wb_we(wb_we),
        .ex_mem_d(ex_mem_d),
        .redirect_req(redirect_req),
        .redirect_target(redirect_target),
        .rs1_refresh_valid(rs1_refresh_valid),
        .rs1_refresh_data(rs1_refresh_data),
        .rs2_refresh_valid(rs2_refresh_valid),
        .rs2_refresh_data(rs2_refresh_data)
    );

    logic ex_writes_rd;
    logic rs1_ex_match, rs2_ex_match;

    assign ex_writes_rd = ex_entry.valid && !ex_entry.fault && ex_entry.reg_write && (ex_entry.rd != 5'd0);
    assign rs1_ex_match = ex_writes_rd && decoded_entry.uses_rs1 && (decoded_entry.rs1 == ex_entry.rd);
    assign rs2_ex_match = ex_writes_rd && decoded_entry.uses_rs2 && (decoded_entry.rs2 == ex_entry.rd);


    ex_mem_reg EX_MEM (
        .clk(clk),
        .rst_n(rst_n),
        .d(ex_fire ? ex_mem_d : '0),
        .we(ex_fire || mem_fire || take_fault),
        .q(ex_mem_q)
    );

    memory memory (
        .run(run),
        .ex_mem_q(ex_mem_q),
        .dmem_valid(dmem_valid),
        .dmem_addr(dmem_addr),
        .dmem_wstrb(dmem_wstrb),
        .dmem_wdata(dmem_wdata),
        .dmem_ready(dmem_ready),
        .dmem_rdata(dmem_rdata),
        .dmem_err(dmem_err),
        .mem_wb_d(mem_wb_d)
    );

    logic rs1_mem_match, rs2_mem_match;
    assign rs1_mem_match = !rs1_ex_match && ex_mem_writes_rd && decoded_entry.uses_rs1 && (decoded_entry.rs1 == ex_mem_rd);
    assign rs2_mem_match = !rs2_ex_match && ex_mem_writes_rd && decoded_entry.uses_rs2 && (decoded_entry.rs2 == ex_mem_rd);

    assign id_load_wait =
        (ex_entry.mem_read && (rs1_ex_match || rs2_ex_match)) ||
        (mem_entry.mem_read && (rs1_mem_match || rs2_mem_match) && !mem_fire);

    assign mem_fire = run && mem_wb_d[205];
    assign ex_mem_room = !mem_entry.valid || mem_fire;
    assign ex_fire = run && ex_mem_d[210] && ex_mem_room;
    assign redirect_fire = ex_fire && redirect_req;

    mem_wb_reg MEM_WB (
        .clk(clk),
        .rst_n(rst_n),
        .d(mem_wb_d),
        .we(1'b1),
        .q(mem_wb_q)
    );

    writeback writeback (
        .rst_n(rst_n),
        .halted(halted),
        .mem_wb_q(mem_wb_q),
        .wb_we(wb_we),
        .wb_rd(wb_rd),
        .wb_wdata(wb_wdata),
        .take_fault(take_fault),
        .retire_valid(retire_valid),
        .retire_pc(retire_pc),
        .retire_instruction(retire_instruction),
        .retire_rd_we(retire_rd_we),
        .retire_rd(retire_rd),
        .retire_rd_data(retire_rd_data)
    );


    assign fault_valid = halted;
    assign run = rst_n && !take_fault && !halted;

    always @(posedge clk) begin
        if (!rst_n) begin
            halted      <= 1'b0;
            fault_cause <= 4'd0;
            fault_pc    <= 32'd0;
            fault_value <= 32'd0;
        end else if (take_fault) begin
            halted      <= 1'b1;
            fault_cause <= wb_entry.fault_cause;
            fault_pc    <= wb_entry.pc;
            fault_value <= wb_entry.fault_value;
        end
    end
endmodule
