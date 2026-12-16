`timescale 1ns/1ps

module tb_sync_fifo;
    localparam int DATA_WIDTH = 8;
    localparam int FIFO_DEPTH = 16;

    logic clk = 0;
    logic rst_n = 0;
    logic wr_en = 0;
    logic rd_en = 0;
    logic [DATA_WIDTH-1:0] wr_data = '0;
    logic [DATA_WIDTH-1:0] rd_data;
    logic full, empty;
    int errors = 0;

    logic [DATA_WIDTH-1:0] q[$];

    sync_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .wr_data(wr_data),
        .rd_data(rd_data),
        .full(full),
        .empty(empty)
    );

    always #5 clk = ~clk;

    always @(negedge rst_n)
        q.delete();

    task automatic write(input logic [DATA_WIDTH-1:0] data);
        bit accepted;
        begin
            @(negedge clk);
            wr_data = data;
            wr_en = 1;

            @(posedge clk);
            accepted = !full;
            if (accepted)
                q.push_back(data);

            @(negedge clk);
            wr_en = 0;
        end
    endtask

    task automatic read();
        bit accepted;
        logic [DATA_WIDTH-1:0] expected;
        begin
            @(negedge clk);
            rd_en = 1;

            @(posedge clk);
            accepted = !empty;
            if (accepted)
                expected = q.pop_front();

            #1;
            if (accepted && rd_data !== expected) begin
                $display("ERROR: Expected %h, got %h", expected, rd_data);
                errors++;
            end

            @(negedge clk);
            rd_en = 0;
        end
    endtask

    task automatic read_write(input logic [DATA_WIDTH-1:0] data);
        bit write_accepted, read_accepted;
        logic [DATA_WIDTH-1:0] expected;
        begin
            @(negedge clk);
            wr_data = data;
            wr_en = 1;
            rd_en = 1;

            @(posedge clk);
            write_accepted = !full;
            read_accepted = !empty;

            if (read_accepted)
                expected = q.pop_front();
            if (write_accepted)
                q.push_back(data);

            #1;
            if (read_accepted && rd_data !== expected) begin
                $display("ERROR during simultaneous read/write: expected %h, got %h",
                         expected, rd_data);
                errors++;
            end

            @(negedge clk);
            wr_en = 0;
            rd_en = 0;
        end
    endtask

    initial begin
        $dumpfile("sim/wave.vcd");
        $dumpvars(0, tb_sync_fifo);

        repeat (3) @(negedge clk);
        rst_n = 1;
        #1;

        if (empty !== 1'b1 || full !== 1'b0) begin
            $display("ERROR after reset: empty=%b full=%b", empty, full);
            errors++;
        end

        write(8'h11);
        write(8'h22);
        read_write(8'h33);
        read();
        read();

        if (empty !== 1'b1 || q.size() != 0) begin
            $display("ERROR after simultaneous read/write test");
            errors++;
        end

        write(8'hA5);

        if (empty !== 1'b0 || full !== 1'b0) begin
            $display("ERROR after write: empty=%b full=%b", empty, full);
            errors++;
        end

        read();

        if (empty !== 1'b1 || full !== 1'b0) begin
            $display("ERROR after read: empty=%b full=%b", empty, full);
            errors++;
        end

        for (int i = 0; i < FIFO_DEPTH; i++)
            write(i);

        if (full !== 1'b1 || empty !== 1'b0 ||
            q.size() != FIFO_DEPTH) begin
            $display("ERROR after fill: full=%b empty=%b q_size=%0d",
                     full, empty, q.size());
            errors++;
        end

        write(8'hEE);

        if (full !== 1'b1 || q.size() != FIFO_DEPTH) begin
            $display("ERROR: write while full was accepted");
            errors++;
        end

        for (int i = 0; i < FIFO_DEPTH; i++)
            read();

        if (empty !== 1'b1 || full !== 1'b0 || q.size() != 0) begin
            $display("ERROR after drain: empty=%b full=%b q_size=%0d",
                     empty, full, q.size());
            errors++;
        end

        read();

        if (empty !== 1'b1 || q.size() != 0) begin
            $display("ERROR: read while empty changed FIFO state");
            errors++;
        end

        for (int i = 0; i < FIFO_DEPTH; i++)
            write(i);

        read_write(8'hEE);

        if (full !== 1'b0 || q.size() != FIFO_DEPTH - 1) begin
            $display("ERROR: simultaneous operation while full");
            errors++;
        end

        for (int i = 0; i < FIFO_DEPTH - 1; i++)
            read();

        if (empty !== 1'b1 || q.size() != 0) begin
            $display("ERROR after draining full-boundary test");
            errors++;
        end

        write(8'h44);
        write(8'h55);

        rst_n = 0;
        #1;

        if (empty !== 1'b1 || full !== 1'b0 || q.size() != 0) begin
            $display("ERROR: reset did not empty FIFO");
            errors++;
        end

        @(negedge clk);
        rst_n = 1;

        write(8'h66);
        read();

        if (empty !== 1'b1 || q.size() != 0) begin
            $display("ERROR: FIFO did not work after reset");
            errors++;
        end

        if (errors == 0)
            $display("PASS: basic, boundaries, simultaneous operations, and reset tests");
        else
            $display("FAIL: %0d error(s)", errors);

        $finish;
    end

endmodule
