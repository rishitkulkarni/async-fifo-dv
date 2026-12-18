`timescale 1ns/1ps

module tb_async_fifo;
    localparam int DATA_WIDTH = 8;
    localparam int FIFO_DEPTH = 16;

    logic wr_clk = 0;
    logic rd_clk = 0;
    logic rst_n = 0;
    logic wr_en = 0;
    logic rd_en = 0;
    logic [DATA_WIDTH-1:0] wr_data = '0;
    logic [DATA_WIDTH-1:0] rd_data;
    logic full, empty;

    logic [DATA_WIDTH-1:0] q[$];

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .wr_clk(wr_clk),
        .rd_clk(rd_clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .wr_data(wr_data),
        .rd_data(rd_data),
        .full(full),
        .empty(empty)
    );

    always #5 wr_clk = ~wr_clk;
    always #7 rd_clk = ~rd_clk;

    always @(negedge rst_n)
        q.delete();

    task automatic write_one(input logic [DATA_WIDTH-1:0] data);
        begin
            @(negedge wr_clk);
            wr_data = data;
            wr_en = 1;

            @(posedge wr_clk);
            if (full !== 1'b0)
                $fatal(1, "Write was not accepted");

            q.push_back(data);

            @(negedge wr_clk);
            wr_en = 0;
        end
    endtask

    task automatic read_one();
        logic [DATA_WIDTH-1:0] expected;
        begin
            @(negedge rd_clk);
            rd_en = 1;

            @(posedge rd_clk);
            if (empty !== 1'b0)
                $fatal(1, "Read was not accepted");

            expected = q.pop_front();

            #1;
            if (rd_data !== expected)
                $fatal(1, "Expected %h, got %h", expected, rd_data);

            @(negedge rd_clk);
            rd_en = 0;
        end
    endtask

    initial begin
        int wait_cycles;
        logic [DATA_WIDTH-1:0] held_data;

        $dumpfile("sim/async_wave.vcd");
        $dumpvars(0, tb_async_fifo);

        repeat (3) @(negedge rd_clk);
        rst_n = 1;

        repeat (4) @(negedge wr_clk);
        repeat (4) @(negedge rd_clk);

        if (empty !== 1'b1 || full !== 1'b0)
            $fatal(1, "Incorrect flags after reset");

        write_one(8'hA5);

        wait_cycles = 0;
        while (empty && wait_cycles < 8) begin
            @(negedge rd_clk);
            wait_cycles++;
        end

        if (empty !== 1'b0)
            $fatal(1, "Read side did not observe the write");

        read_one();

        if (empty !== 1'b1 || q.size() != 0)
            $fatal(1, "FIFO not empty after read");

        for (int i = 0; i < FIFO_DEPTH; i++)
            write_one(i);

        if (full !== 1'b1 || q.size() != FIFO_DEPTH)
            $fatal(1, "FIFO did not become full after %0d writes", FIFO_DEPTH);

        @(negedge wr_clk);
        wr_data = 8'hEE;
        wr_en = 1;

        @(posedge wr_clk);
        if (full !== 1'b1)
            $fatal(1, "FIFO was not full during rejected write");

        @(negedge wr_clk);
        wr_en = 0;

        for (int i = 0; i < FIFO_DEPTH; i++)
            read_one();

        if (empty !== 1'b1 || q.size() != 0)
            $fatal(1, "FIFO did not become empty after draining");

        held_data = rd_data;

        @(negedge rd_clk);
        rd_en = 1;

        @(posedge rd_clk);
        if (empty !== 1'b1)
            $fatal(1, "FIFO was not empty during rejected read");

        #1;
        if (rd_data !== held_data)
            $fatal(1, "rd_data changed on a rejected read");

        @(negedge rd_clk);
        rd_en = 0;

        $display("PASS: async FIFO single read/write, fill/drain, overflow/underflow");
        $finish;
    end

endmodule
