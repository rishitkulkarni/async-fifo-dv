`timescale 1ns/1ps

module tb_async_fifo;
    localparam int DATA_WIDTH = 8;
    localparam int FIFO_DEPTH = 16;
    localparam int AW = $clog2(FIFO_DEPTH);

    logic wr_clk = 0;
    logic rd_clk = 0;
    logic rst_n = 0;
    logic wr_en = 0;
    logic rd_en = 0;
    logic [DATA_WIDTH-1:0] wr_data = '0;
    logic [DATA_WIDTH-1:0] rd_data;
    logic full, empty;

    logic [DATA_WIDTH-1:0] q[$];

    int wr_half = 5;
    int rd_half = 7;
    int unsigned seed = 1;
    int unsigned wr_rng;
    int unsigned rd_rng;

    int unsigned cov_full = 0;
    int unsigned cov_empty = 0;
    int unsigned cov_overflow = 0;
    int unsigned cov_underflow = 0;
    int unsigned cov_wr_wrap = 0;
    int unsigned cov_rd_wrap = 0;
    int unsigned cov_reset_traffic = 0;
    int unsigned accepted_writes = 0;
    int unsigned accepted_reads = 0;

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

    initial begin
        if ($value$plusargs("WR_HALF=%d", wr_half)) begin end
        if (wr_half < 2)
            $fatal(1, "WR_HALF must be at least 2");

        forever begin
            #(wr_half);
            wr_clk = ~wr_clk;
        end
    end

    initial begin
        if ($value$plusargs("RD_HALF=%d", rd_half)) begin end
        if (rd_half < 2)
            $fatal(1, "RD_HALF must be at least 2");

        forever begin
            #(rd_half);
            rd_clk = ~rd_clk;
        end
    end

    always @(negedge rst_n)
        q.delete();

    function automatic int unsigned next_wr_random();
        wr_rng = wr_rng ^ (wr_rng << 13);
        wr_rng = wr_rng ^ (wr_rng >> 17);
        wr_rng = wr_rng ^ (wr_rng << 5);
        return wr_rng;
    endfunction

    function automatic int unsigned next_rd_random();
        rd_rng = rd_rng ^ (rd_rng << 13);
        rd_rng = rd_rng ^ (rd_rng >> 17);
        rd_rng = rd_rng ^ (rd_rng << 5);
        return rd_rng;
    endfunction

    task automatic write_one(input logic [DATA_WIDTH-1:0] data);
        @(negedge wr_clk);
        wr_data = data;
        wr_en = 1;

        @(negedge wr_clk);
        wr_en = 0;
    endtask

    task automatic read_one();
        @(negedge rd_clk);
        rd_en = 1;

        @(negedge rd_clk);
        rd_en = 0;
    endtask

    task automatic generate_writes(input int cycles);
        int unsigned value;

        for (int i = 0; i < cycles; i++) begin
            value = next_wr_random();

            if ((value % 100) < 70)
                write_one(next_wr_random());
            else
                @(negedge wr_clk);
        end
    endtask

    task automatic generate_reads(input int cycles);
        int unsigned value;

        for (int i = 0; i < cycles; i++) begin
            value = next_rd_random();

            if ((value % 100) < 70)
                read_one();
            else
                @(negedge rd_clk);
        end
    endtask

    task automatic score_write(input logic [DATA_WIDTH-1:0] data);
        q.push_back(data);

        if (q.size() > FIFO_DEPTH)
            $fatal(1, "Scoreboard exceeded FIFO depth");
    endtask

    task automatic score_take(output logic [DATA_WIDTH-1:0] expected);
        if (q.size() == 0)
            $fatal(1, "Read accepted with empty scoreboard");

        expected = q.pop_front();
    endtask

    task automatic reset_during_traffic();
        int attempts;

        repeat (12) @(negedge wr_clk);
        #0.1;

        attempts = 0;
        while (wr_en !== 1'b1 && attempts < 80) begin
            @(negedge wr_clk);
            #0.1;
            attempts++;
        end

        if (wr_en !== 1'b1)
            $fatal(1, "No write request available for traffic reset");

        cov_reset_traffic++;
        rst_n = 0;

        repeat (4) @(negedge wr_clk);
        repeat (4) @(negedge rd_clk);
        #0.1;
        rst_n = 1;
    endtask

    always @(posedge wr_clk) begin
        logic [AW:0] pointer_before;
        bit accepted;

        if (rst_n && dut.wr_rst_n) begin
            pointer_before = dut.wr_bin;
            accepted = wr_en && !full;

            if (full === 1'b1)
                cov_full++;

            if (wr_en && full === 1'b1)
                cov_overflow++;

            if (accepted) begin
                score_write(wr_data);
                accepted_writes++;

                if (pointer_before[AW-1:0] == FIFO_DEPTH - 1)
                    cov_wr_wrap++;
            end

            #1;
            if (rst_n && dut.wr_rst_n) begin
                assert (dut.wr_bin ===
                        (pointer_before + (accepted ? 1'b1 : 1'b0)))
                    else $fatal(1, "Write pointer advanced incorrectly");
            end
        end
    end

    always @(posedge rd_clk) begin
        logic [AW:0] pointer_before;
        logic [DATA_WIDTH-1:0] expected;
        bit accepted;

        if (rst_n && dut.rd_rst_n) begin
            pointer_before = dut.rd_bin;
            accepted = rd_en && !empty;

            if (empty === 1'b1)
                cov_empty++;

            if (rd_en && empty === 1'b1)
                cov_underflow++;

            if (accepted) begin
                score_take(expected);
                accepted_reads++;

                if (pointer_before[AW-1:0] == FIFO_DEPTH - 1)
                    cov_rd_wrap++;
            end

            #1;
            if (rst_n && dut.rd_rst_n) begin
                assert (dut.rd_bin ===
                        (pointer_before + (accepted ? 1'b1 : 1'b0)))
                    else $fatal(1, "Read pointer advanced incorrectly");

                if (accepted && rd_data !== expected)
                    $fatal(1, "Expected %h, got %h", expected, rd_data);
            end
        end
    end

    initial begin
        int wait_cycles;
        int drain_steps;
        logic [DATA_WIDTH-1:0] held_data;

        if ($value$plusargs("SEED=%d", seed)) begin end
        if (seed == 0)
            seed = 1;

        wr_rng = seed ^ 32'hA5A5A5A5;
        rd_rng = seed ^ 32'h5A5A5A5A;

        if (wr_rng == 0)
            wr_rng = 1;
        if (rd_rng == 0)
            rd_rng = 1;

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

        fork
            generate_writes(200);
            generate_reads(200);
        join

        drain_steps = 0;
        while ((q.size() != 0 || empty !== 1'b1) &&
               drain_steps < FIFO_DEPTH * 8) begin
            if (empty === 1'b0)
                read_one();
            else
                @(negedge rd_clk);

            drain_steps++;
        end

        if (q.size() != 0 || empty !== 1'b1)
            $fatal(1, "First random phase did not drain");

        fork
            generate_writes(160);
            generate_reads(160);
            reset_during_traffic();
        join

        drain_steps = 0;
        while ((q.size() != 0 || empty !== 1'b1) &&
               drain_steps < FIFO_DEPTH * 8) begin
            if (empty === 1'b0)
                read_one();
            else
                @(negedge rd_clk);

            drain_steps++;
        end

        if (q.size() != 0 || empty !== 1'b1)
            $fatal(1, "Traffic reset phase did not drain");

        repeat (4) @(negedge wr_clk);

        if (full !== 1'b0)
            $fatal(1, "Full remained set after draining");

        if (cov_full == 0 || cov_empty == 0 ||
            cov_overflow == 0 || cov_underflow == 0 ||
            cov_wr_wrap == 0 || cov_rd_wrap == 0 ||
            cov_reset_traffic == 0)
            $fatal(1, "A required coverage case was not reached");

        $display("CONFIG seed=%0d wr_half=%0d rd_half=%0d",
                 seed, wr_half, rd_half);
        $display("COVERAGE full=%0d empty=%0d overflow=%0d underflow=%0d wr_wrap=%0d rd_wrap=%0d reset_traffic=%0d",
                 cov_full, cov_empty, cov_overflow, cov_underflow,
                 cov_wr_wrap, cov_rd_wrap, cov_reset_traffic);
        $display("TRANSFERS writes=%0d reads=%0d",
                 accepted_writes, accepted_reads);
        $display("PASS: async FIFO regression");
        $finish;
    end

endmodule
