module sync_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int FIFO_DEPTH = 16
) (
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic                  wr_en,
    input  logic                  rd_en,
    input  logic [DATA_WIDTH-1:0] wr_data,
    output logic [DATA_WIDTH-1:0] rd_data,
    output logic                  full,
    output logic                  empty
);

    localparam int AW = $clog2(FIFO_DEPTH);

    logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];
    logic [AW:0] wr_ptr, rd_ptr;
    logic write_ok, read_ok;

    assign empty = (wr_ptr == rd_ptr);

    assign full = (wr_ptr[AW] != rd_ptr[AW]) &&
                  (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);

    assign write_ok = wr_en && !full;
    assign read_ok  = rd_en && !empty;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            wr_ptr <= '0;
        else if (write_ok)
            wr_ptr <= wr_ptr + 1'b1;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rd_ptr <= '0;
        else if (read_ok)
            rd_ptr <= rd_ptr + 1'b1;
    end

    always_ff @(posedge clk) begin
        if (rst_n && write_ok)
            mem[wr_ptr[AW-1:0]] <= wr_data;

        if (rst_n && read_ok)
            rd_data <= mem[rd_ptr[AW-1:0]];
    end

endmodule
