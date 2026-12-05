module tb_rv32i_core #(
    parameter int RAM_ADDR_BITS = 16
);
    localparam int MIN_TIMEOUT_CYCLES = 50;

    typedef struct packed {
        logic [31:0] pc;
        logic [31:0] instruction;
        logic        rd_we;
        logic [ 4:0] rd;
        logic [31:0] data;
    } retirement_t;

    typedef struct packed {
        logic [31:0] addr;
        logic [ 3:0] wstrb;
        logic [31:0] data;
    } data_transfer_t;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    bit test_passed = 1'b0;
    string test_name;
    retirement_t expected_retirements[$];
    data_transfer_t expected_data_transfers[$];
    logic [ 3:0] expected_fault_cause;
    logic [31:0] expected_fault_pc;
    int unsigned retire_count = 0;
    int unsigned data_transfer_count = 0;
    int unsigned imem_wait_count = 0;
    int unsigned dmem_wait_count = 0;

    logic [31:0] wait_seed;
    logic [31:0] imem_rng, dmem_rng;
    logic [ 1:0] imem_delay, dmem_delay;

    // Instruction memory
    logic        imem_valid;
    logic [31:0] imem_addr;
    logic        imem_ready;
    logic        imem_err;
    logic [31:0] imem_rdata;

    // Data memory
    logic        dmem_valid;
    logic [31:0] dmem_addr;
    logic [ 3:0] dmem_wstrb;
    logic [31:0] dmem_wdata;
    logic        dmem_ready;
    logic        dmem_err;
    logic [31:0] dmem_rdata;

    // Core outputs for the testbench to observe
    logic        fault_valid;
    logic [ 3:0] fault_cause;
    logic [31:0] fault_pc;
    logic [31:0] fault_value;
    logic        retire_valid;
    logic [31:0] retire_pc;
    logic [31:0] retire_instruction;
    logic        retire_rd_we;
    logic [ 4:0] retire_rd;
    logic [31:0] retire_rd_data;

    always #5ns clk = ~clk;

    rv32i_core dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .imem_valid         (imem_valid),
        .imem_addr          (imem_addr),
        .imem_ready         (imem_ready),
        .imem_err           (imem_err),
        .imem_rdata         (imem_rdata),
        .dmem_valid         (dmem_valid),
        .dmem_addr          (dmem_addr),
        .dmem_wstrb         (dmem_wstrb),
        .dmem_wdata         (dmem_wdata),
        .dmem_ready         (dmem_ready),
        .dmem_err           (dmem_err),
        .dmem_rdata         (dmem_rdata),
        .fault_valid        (fault_valid),
        .fault_cause        (fault_cause),
        .fault_pc           (fault_pc),
        .fault_value        (fault_value),
        .retire_valid       (retire_valid),
        .retire_pc          (retire_pc),
        .retire_instruction (retire_instruction),
        .retire_rd_we       (retire_rd_we),
        .retire_rd          (retire_rd),
        .retire_rd_data     (retire_rd_data)
    );

    shared_ram #(.ADDR_BITS(RAM_ADDR_BITS)) ram (
        .clk        (clk),
        .rst_n      (rst_n),
        .imem_valid (imem_valid && (imem_delay == 0)),
        .imem_addr  (imem_addr),
        .imem_ready (imem_ready),
        .imem_err   (imem_err),
        .imem_rdata (imem_rdata),
        .dmem_valid (dmem_valid && (dmem_delay == 0)),
        .dmem_addr  (dmem_addr),
        .dmem_wstrb (dmem_wstrb),
        .dmem_wdata (dmem_wdata),
        .dmem_ready (dmem_ready),
        .dmem_err   (dmem_err),
        .dmem_rdata (dmem_rdata)
    );

    function automatic logic [31:0] next_rng(input logic [31:0] current);
        logic [31:0] state;
        state = current ^ (current << 13);
        state = state ^ (state >> 17);
        return state ^ (state << 5);
    endfunction

    // Each port keeps its chosen delay until a request arrives and completes.
    always @(posedge clk) begin
        if (!rst_n) begin
            imem_delay <= 0;
            dmem_delay <= 0;
            imem_rng <= (wait_seed ^ 32'ha341_316c) | 32'd1;
            dmem_rng <= (wait_seed ^ 32'hc801_3ea4) | 32'd1;
        end else if (wait_seed != 0) begin
            if (imem_valid) begin
                if (imem_delay != 0) begin
                    imem_delay <= imem_delay - 1'b1;
                end else begin
                    imem_delay <= imem_rng[1:0];
                    imem_rng <= next_rng(imem_rng);
                end
            end
            if (dmem_valid) begin
                if (dmem_delay != 0) begin
                    dmem_delay <= dmem_delay - 1'b1;
                end else begin
                    dmem_delay <= dmem_rng[1:0];
                    dmem_rng <= next_rng(dmem_rng);
                end
            end
        end
    end

    imem_request_held: assert property (@(posedge clk) disable iff (!rst_n)
        imem_valid && !imem_ready |=> imem_valid && $stable(imem_addr)
    ) else $fatal(1, "Instruction request changed while waiting for ready");

    dmem_request_held: assert property (@(posedge clk) disable iff (!rst_n)
        dmem_valid && !dmem_ready |=> dmem_valid && $stable({dmem_addr, dmem_wstrb, dmem_wdata})
    ) else $fatal(1, "Data request changed while waiting for ready");

    initial begin
        int reference_file;
        string image_path, reference_path;
        string record_type;
        retirement_t expected_retirement;
        data_transfer_t expected_transfer;
        bit trap_found;
        int timeout_cycles;

        if (!$value$plusargs("test=%s", test_name))
            test_name = "smoke";
        if (!$value$plusargs("image=%s", image_path))
            image_path = $sformatf("sim/%s.hex", test_name);
        if (!$value$plusargs("reference=%s", reference_path))
            reference_path = $sformatf("work/%s.reference", test_name);
        if (!$value$plusargs("wait_seed=%d", wait_seed))
            wait_seed = 0;

        reference_file = $fopen(reference_path, "r");
        if (reference_file == 0)
            $fatal(1, "Generate the reference trace for %s using sim/run.do", test_name);

        trap_found = 1'b0;
        while ($fscanf(reference_file, "%s", record_type) == 1) begin
            if (trap_found)
                $fatal(1, "Unexpected reference record after terminal trap for %s", test_name);

            case (record_type)
                "RETIRE": begin
                    if ($fscanf(reference_file, "%h %h %h %h %h",
                                expected_retirement.pc, expected_retirement.instruction,
                                expected_retirement.rd_we, expected_retirement.rd,
                                expected_retirement.data) != 5)
                        $fatal(1, "Invalid retirement record in reference trace for %s", test_name);
                    expected_retirements.push_back(expected_retirement);
                end
                "MEM": begin
                    if ($fscanf(reference_file, "%h %h %h", expected_transfer.addr,
                                expected_transfer.wstrb, expected_transfer.data) != 3)
                        $fatal(1, "Invalid data transfer record in reference trace for %s", test_name);
                    expected_data_transfers.push_back(expected_transfer);
                end
                "TRAP": begin
                    if ($fscanf(reference_file, "%h %h", expected_fault_cause, expected_fault_pc) != 2)
                        $fatal(1, "Invalid terminal trap in reference trace for %s", test_name);
                    trap_found = 1'b1;
                end
                default: $fatal(1, "Unknown reference record %s", record_type);
            endcase
        end
        $fclose(reference_file);
        if (!trap_found)
            $fatal(1, "Reference trace for %s is missing its terminal trap", test_name);

        foreach (ram.memory[word_index]) begin
            ram.memory[word_index] = '0;
        end
        $readmemh(image_path, ram.memory, 0, $high(ram.memory));

        timeout_cycles = 20 + ((wait_seed == 0) ? 8 : 20) * expected_retirements.size();
        if (timeout_cycles < MIN_TIMEOUT_CYCLES)
            timeout_cycles = MIN_TIMEOUT_CYCLES;

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        repeat (timeout_cycles) @(negedge clk);
        $fatal(1, "%s test timed out after %0d cycles waiting for the terminal trap",
               test_name, timeout_cycles);
    end

    always @(posedge clk) begin
        if (rst_n && imem_valid && !imem_ready)
            imem_wait_count++;
        if (rst_n && dmem_valid && !dmem_ready)
            dmem_wait_count++;

        if (rst_n && dmem_valid && dmem_ready) begin
            data_transfer_t expected;
            logic [31:0] actual_data;
            logic [31:0] byte_mask;

            if (data_transfer_count >= expected_data_transfers.size())
                $fatal(1, "Unexpected data transfer at address 0x%08h", dmem_addr);

            expected = expected_data_transfers[data_transfer_count];
            byte_mask = {{8{expected.wstrb[3]}}, {8{expected.wstrb[2]}},
                         {8{expected.wstrb[1]}}, {8{expected.wstrb[0]}}};
            actual_data = (expected.wstrb == 4'b0000) ? dmem_rdata : (dmem_wdata & byte_mask);
            if (dmem_err !== 1'b0 || dmem_addr !== expected.addr ||
                dmem_wstrb !== expected.wstrb || actual_data !== expected.data) begin
                $fatal(1, "Data transfer %0d expected addr=0x%08h wstrb=%b data=0x%08h, got addr=0x%08h wstrb=%b data=0x%08h err=%b",
                       data_transfer_count + 1, expected.addr, expected.wstrb, expected.data,
                       dmem_addr, dmem_wstrb, actual_data, dmem_err);
            end
            data_transfer_count++;
        end

        if (rst_n && retire_valid) begin
            retirement_t expected;

            if (retire_count >= expected_retirements.size())
                $fatal(1, "Unexpected extra retirement at PC 0x%08h", retire_pc);

            expected = expected_retirements[retire_count];
            if (retire_pc !== expected.pc || retire_instruction !== expected.instruction ||
                retire_rd_we !== expected.rd_we ||
                (expected.rd_we && (retire_rd !== expected.rd || retire_rd_data !== expected.data))) begin
                $fatal(1, "Retirement %0d expected PC=0x%08h insn=0x%08h we=%b x%0d=%0d, got PC=0x%08h insn=0x%08h we=%b x%0d=%0d",
                       retire_count + 1, expected.pc, expected.instruction, expected.rd_we,
                       expected.rd, expected.data, retire_pc, retire_instruction, retire_rd_we,
                       retire_rd, retire_rd_data);
            end
            retire_count++;
        end

        if (rst_n && fault_valid) begin
            if (retire_valid !== 1'b0 || fault_cause !== expected_fault_cause ||
                fault_pc !== expected_fault_pc || fault_value !== 32'd0) begin
                $fatal(1, "Expected trap cause=%0d PC=0x%08h, got cause=%0d PC=0x%08h value=0x%08h retire_valid=%b",
                       expected_fault_cause, expected_fault_pc, fault_cause, fault_pc, fault_value, retire_valid);
            end
            if (retire_count != expected_retirements.size() ||
                data_transfer_count != expected_data_transfers.size()) begin
                $fatal(1, "Terminal trap after %0d/%0d retirements and %0d/%0d data transfers",
                       retire_count, expected_retirements.size(),
                       data_transfer_count, expected_data_transfers.size());
            end
            test_passed = 1'b1;
            $display("PASS RV32I %s test retired=%0d transfers=%0d fetch_waits=%0d data_waits=%0d",
                     test_name, retire_count, data_transfer_count, imem_wait_count, dmem_wait_count);
            $finish;
        end
    end
endmodule
