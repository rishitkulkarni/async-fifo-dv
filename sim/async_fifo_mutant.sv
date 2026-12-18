module async_fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int FIFO_DEPTH = 16
) (
    input  logic                  wr_clk,
    input  logic                  rd_clk,
    input  logic                  rst_n,
    input  logic                  wr_en,
    input  logic                  rd_en,
    input  logic [DATA_WIDTH-1:0] wr_data,
    output logic [DATA_WIDTH-1:0] rd_data,
    output logic                  full,
    output logic                  empty
);

    localparam int AW = $clog2(FIFO_DEPTH);
    localparam logic [AW:0] FULL_MASK = {2'b11, {(AW-1){1'b0}}};

    logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];

    logic [AW:0] wr_bin, rd_bin;
    logic [AW:0] wr_gray, rd_gray;
    logic [AW:0] rd_gray_wr_sync1, rd_gray_wr_sync2;
    logic [AW:0] wr_gray_rd_sync1, wr_gray_rd_sync2;

    logic [1:0] wr_rst_pipe, rd_rst_pipe;
    logic wr_rst_n, rd_rst_n;

    always_ff @(posedge wr_clk or negedge rst_n) begin
        if (!rst_n)
            wr_rst_pipe <= '0;
        else
            wr_rst_pipe <= {wr_rst_pipe[0], 1'b1};
    end

    always_ff @(posedge rd_clk or negedge rst_n) begin
        if (!rst_n)
            rd_rst_pipe <= '0;
        else
            rd_rst_pipe <= {rd_rst_pipe[0], 1'b1};
    end

    assign wr_rst_n = wr_rst_pipe[1];
    assign rd_rst_n = rd_rst_pipe[1];

    function automatic logic [AW:0] bin2gray(input logic [AW:0] bin);
        return {bin[AW], bin[AW-1:0] ^ bin[AW:1]};
    endfunction

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_bin  <= '0;
            wr_gray <= '0;
        end else if (wr_en && !full) begin
            wr_bin  <= wr_bin + 1'b1;
            wr_gray <= bin2gray(wr_bin + 1'b1);
        end
    end

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_bin  <= '0;
            rd_gray <= '0;
        end else if (rd_en && !empty) begin
            rd_bin  <= rd_bin + 1'b1;
            rd_gray <= bin2gray(rd_bin + 1'b1);
        end
    end

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            rd_gray_wr_sync1 <= '0;
            rd_gray_wr_sync2 <= '0;
        end else begin
            rd_gray_wr_sync1 <= rd_gray;
            rd_gray_wr_sync2 <= rd_gray_wr_sync1;
        end
    end

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_gray_rd_sync1 <= '0;
            wr_gray_rd_sync2 <= '0;
        end else begin
            wr_gray_rd_sync1 <= wr_gray;
            wr_gray_rd_sync2 <= wr_gray_rd_sync1;
        end
    end

    assign empty = (rd_gray == wr_gray_rd_sync2);
    assign full  = (wr_gray == (rd_gray_wr_sync2 ^ FULL_MASK));

    always_ff @(posedge wr_clk) begin
        if (wr_rst_n && wr_en && !full)
            mem[wr_bin[AW-1:0]] <= wr_data;
    end

    always_ff @(posedge rd_clk) begin
        if (rd_rst_n && rd_en && !empty)
            rd_data <= mem[rd_bin[AW-1:0]] ^ 1'b1;
    end

endmodule

