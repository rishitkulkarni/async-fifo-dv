module sync_fifo #(parameter int DATA_WIDTH = 8 , int FIFO_DEPTH = 8)
(
    input logic clk,
    input logic rst_n,
    input logic wr_en,
    input logic rd_en,
    input logic [DATA_WIDTH-1:0] wr_data,
    output logic [DATA_WIDTH-1:0] rd_data,
    output logic full,
    output logic empty
)
localparam AW = $clog2(FIFO_DEPTH);
logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];
logic [AW-1:0] rd_ptr, wr_ptr;

assign empty = (rd_ptr == wr_ptr);
assign full = (rd_ptr != wr_ptr) && (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);

logic write_ok ,  read_ok;
assign write_ok = wr_en && !full;
assign read_ok = rd_en && !empty;

always_ff @(posedge clk or negedge rst_n)
begin
    if(!rst_n) begin
        wr_ptr <= '0;
    end
    else if(write_ok) begin
        mem[wr_ptr] <= wr_data;
        wr_ptr <= wr_ptr + 1'b1;
    end
end

always_ff @(posedge clk or negedge rst_n)
begin
    if(!rst_n) begin
        rd_ptr <= 0 ;
    end
    else if (read_ok) begin
        rd_ptr <= rd_ptr + 1'b1;
    end
end

always_ff @(posedge clk or negedge rst_n)
begin
    if(rst_n && read_ok)
        rd_data <= mem[rd_ptr[AW-1:0]];
end

endmodule
