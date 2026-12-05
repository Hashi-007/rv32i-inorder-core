package pipeline_types_pkg;

    typedef struct packed {
        // Instruction and fault context
        logic        valid;
        logic [31:0] pc;
        logic [31:0] instr;
        logic        fault;
        logic [ 3:0] fault_cause;
        logic [31:0] fault_value;

        // Register indices, operands, and immediate
        logic [ 4:0] rs1;
        logic [ 4:0] rs2;
        logic [ 4:0] rd;
        logic        uses_rs1;
        logic        uses_rs2;
        logic [31:0] rs1_data;
        logic [31:0] rs2_data;
        logic [31:0] imm;

        // Execute, memory, and writeback controls
        logic [ 3:0] alu_op;
        logic        alu_a_sel;
        logic        alu_b_sel;
        logic [ 1:0] flow_class;
        logic [ 2:0] branch_cond;
        logic        reg_write;
        logic [ 1:0] wb_sel;
        logic        mem_read;
        logic        mem_write;
        logic [ 1:0] mem_size;
        logic        load_signed;
    } id_ex_entry_t;

    typedef struct packed {
        // Instruction and fault context
        logic        valid;
        logic [31:0] pc;
        logic [31:0] instr;
        logic        fault;
        logic [ 3:0] fault_cause;
        logic [31:0] fault_value;

        // Execute results
        logic [31:0] alu_result;
        logic [31:0] store_data;
        logic [31:0] link_value;

        // Destination and downstream controls
        logic [ 4:0] rd;
        logic        reg_write;
        logic [ 1:0] wb_sel;
        logic        mem_read;
        logic        mem_write;
        logic [ 1:0] mem_size;
        logic        load_signed;
    } ex_mem_entry_t;

    typedef struct packed {
        // Instruction and fault context
        logic        valid;
        logic [31:0] pc;
        logic [31:0] instr;
        logic        fault;
        logic [ 3:0] fault_cause;
        logic [31:0] fault_value;

        // Writeback result sources
        logic [31:0] alu_result;
        logic [31:0] load_value;
        logic [31:0] link_value;

        // Destination and writeback controls
        logic [ 4:0] rd;
        logic        reg_write;
        logic [ 1:0] wb_sel;
    } mem_wb_entry_t;

endpackage
