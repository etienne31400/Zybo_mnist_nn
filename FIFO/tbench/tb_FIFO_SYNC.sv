`timescale 1ns/1ps

module tb_FIFO_SYNC();

  logic i_clk;
  logic i_rst;
  logic i_rd_en;
  logic i_wr_en;
  logic [15:0] i_data_out;
  logic [15:0] i_data_in;
  logic i_fifo_full;
  logic i_fifo_empty;

  FIFO_SYNC #(
    .g_DATA_WIDTH (16),
    .g_FIFO_SIZE  (4)
  ) dut (
    .CLK_i        (i_clk),
    .RST_i        (i_rst),
    .RD_EN_i      (i_rd_en),
    .DATA_OUT_o   (i_data_out),
    .DATA_IN_i    (i_data_in),
    .WR_EN_i      (i_wr_en),
    .FIFO_FULL_o  (i_fifo_full),
    .FIFO_EMPTY_o (i_fifo_empty)
  );

  initial begin 
    i_clk = 0; 
    forever #5  i_clk = ~i_clk;
  end

  initial begin
    i_rst = 1'b1;
    i_rd_en = 1'b0;
    i_wr_en = 1'b0;
    i_data_in = 16'd0;

    repeat (5) @(posedge i_clk);
    i_rst =1'b0;
    @(posedge i_clk);
    i_wr_en = 1'b1;
    i_data_in = 16'd1111;
    @(posedge i_clk);
    i_data_in = 16'd2222;
    @(posedge i_clk);
    i_data_in = 16'd3333;
    @(posedge i_clk);
    i_data_in = 16'd4444;
    @(posedge i_clk);
    i_data_in = 16'd5555;
    @(posedge i_clk);
    i_wr_en = 1'b0;
    @(posedge i_clk);
    i_rd_en = 1'b0;
    @(posedge i_clk);
    i_rd_en = 1'b1;
    repeat (5) @(posedge i_clk);
    i_rd_en = 1'b0;
    @(posedge i_clk);
    i_wr_en = 1'b1;
    i_data_in = 16'd1111;
    @(posedge i_clk);
    i_wr_en = 1'b0;
    @(posedge i_clk);
    i_wr_en = 1'b1;
    i_rd_en = 1'b1;
    i_data_in = 16'd1234;
    @(posedge i_clk);
    i_wr_en = 1'b0;
    i_rd_en = 1'b0;
  end

endmodule