//////////////////////////////////////////////////////////////////////////////////
//                                                                              //
//                                                                              //
//  Author: meisq                                                               //
//          msq@qq.com                                                          //
//          ALINX(shanghai) Technology Co.,Ltd                                  //
//          heijin                                                              //
//     WEB: http://www.alinx.cn/                                                //
//     BBS: http://www.heijin.org/                                              //
//                                                                              //
//////////////////////////////////////////////////////////////////////////////////
//                                                                              //
// Copyright (c) 2017,ALINX(shanghai) Technology Co.,Ltd                        //
//                    All rights reserved                                       //
//                                                                              //
// This source file may be used and distributed without restriction provided    //
// that this copyright statement is not removed from the file and that any      //
// derivative work contains the original copyright notice and the associated    //
// disclaimer.                                                                  //
//                                                                              //
//////////////////////////////////////////////////////////////////////////////////

//================================================================================
//  Revision History:
//  Date          By            Revision    Change Description
//--------------------------------------------------------------------------------
//2020/3/16                   1.0          Original
//*******************************************************************************/
module ad9238_sample(
	input                       adc_clk,
	input                       adc_rst_n,
	input[11:0]                 adc_data,
	
    input  [31:0]               sample_len,        //sample length
	input                       sample_start,      //sample start 
	output reg                  start_clr,         //clear start register
	input                       start_clr_ack ,    //ack
	
	// 触发相关输入
	input  [15:0]               trigger_threshold, //触发阈值
	input                       trigger_enable,    //触发使能
	input                       trigger_edge_sel,  //边沿选择: 0=上升沿, 1=下降沿
	input                       trigger_mode,      //触发模式: 0=正常模式, 1=触发模式
	
    output [15:0]               M_AXIS_tdata,
    output [1:0]                M_AXIS_tkeep,
    output                      M_AXIS_tlast,
    input                       M_AXIS_tready,
    output                      M_AXIS_tvalid,
    input [0:0]                 M_AXIS_RSTN,
	input                       M_AXIS_CLK
);


localparam       S_IDLE    		= 0;
localparam       S_SAMP_WAIT    = 1;
localparam       S_WAIT_TRIGGER = 2;
localparam       S_SAMPLE  		= 3;
reg[2:0]         state;


reg[31:0]       sample_cnt;     //sample counter
reg[7:0]        wait_cnt;       //used for debug


reg          	adc_buf_wr   ;     //fifo write enable
reg [15:0]   	adc_buf_data ;     //fifo write data
wire         	adc_buf_rd  ;		//fifo read enable
reg          	adc_buf_rd_d0 ;     
wire         	empty;				//fifo empty


reg         	sample_start_d0 ;
reg         	sample_start_d1 ;
reg         	sample_start_d2 ;
reg [31:0]  	sample_len_d0 ;
reg [31:0]  	sample_len_d1 ;
reg [31:0]  	sample_len_d2 ;
reg             start_clr_ack_d0 ;
reg             start_clr_ack_d1 ;
reg             start_clr_ack_d2 ;

reg [31:0]   	dma_len_d0 ;
reg [31:0]   	dma_len_d1 ;
reg [31:0]   	dma_len_d2 ;
reg [31:0]   	dma_cnt ;			//dma counter

reg         	tvalid_en ;			//tvalid enable signal

// 触发相关同步信号
reg [15:0]      trigger_threshold_d0, trigger_threshold_d1, trigger_threshold_d2;
reg             trigger_enable_d0, trigger_enable_d1, trigger_enable_d2;
reg             trigger_edge_sel_d0, trigger_edge_sel_d1, trigger_edge_sel_d2;
reg             trigger_mode_d0, trigger_mode_d1, trigger_mode_d2;

// 边沿检测相关信号
reg [15:0]      adc_data_prev;      // 前一个ADC数据
reg             trigger_detected;   // 触发检测标志
wire            trigger_condition;  // 触发条件

// 超时处理相关信号
parameter       TIMEOUT_CYCLES = 32'd6500000;  // 0.1秒超时 (65MHz时钟)
reg [31:0]      timeout_counter;    // 超时计数器
reg             timeout_occurred;   // 超时标志







/* Async data to sync clock domain */
always@(posedge adc_clk or negedge adc_rst_n)
begin
	if(adc_rst_n == 1'b0)
	begin
		sample_start_d0    <= 1'b0;
		sample_start_d1    <= 1'b0;
		sample_start_d2    <= 1'b0;
		sample_len_d0      <= 32'd0 ;
		sample_len_d1      <= 32'd0 ;
		sample_len_d2      <= 32'd0 ;
		start_clr_ack_d0   <= 1'b0 ;
		start_clr_ack_d1   <= 1'b0 ;		
		start_clr_ack_d2   <= 1'b0 ;
		// 触发信号同步
		trigger_threshold_d0 <= 16'd0;
		trigger_threshold_d1 <= 16'd0;
		trigger_threshold_d2 <= 16'd0;
		trigger_enable_d0    <= 1'b0;
		trigger_enable_d1    <= 1'b0;
		trigger_enable_d2    <= 1'b0;
		trigger_edge_sel_d0  <= 1'b0;
		trigger_edge_sel_d1  <= 1'b0;
		trigger_edge_sel_d2  <= 1'b0;
		trigger_mode_d0      <= 1'b0;
		trigger_mode_d1      <= 1'b0;
		trigger_mode_d2      <= 1'b0;
	end	
	else 
	begin
         sample_start_d0    <= sample_start;
         sample_start_d1    <= sample_start_d0;
         sample_start_d2    <= sample_start_d1;
         sample_len_d0      <= sample_len ;
         sample_len_d1      <= sample_len_d0 ;
         sample_len_d2      <= sample_len_d1 ;
		 start_clr_ack_d0   <= start_clr_ack ;
         start_clr_ack_d1   <= start_clr_ack_d0 ;        
         start_clr_ack_d2   <= start_clr_ack_d1 ;
         // 触发信号同步
         trigger_threshold_d0 <= trigger_threshold;
         trigger_threshold_d1 <= trigger_threshold_d0;
         trigger_threshold_d2 <= trigger_threshold_d1;
         trigger_enable_d0    <= trigger_enable;
         trigger_enable_d1    <= trigger_enable_d0;
         trigger_enable_d2    <= trigger_enable_d1;
         trigger_edge_sel_d0  <= trigger_edge_sel;
         trigger_edge_sel_d1  <= trigger_edge_sel_d0;
         trigger_edge_sel_d2  <= trigger_edge_sel_d1;
         trigger_mode_d0      <= trigger_mode;
         trigger_mode_d1      <= trigger_mode_d0;
         trigger_mode_d2      <= trigger_mode_d1;
     end    
end

/* Expand adc data to 16 bits */
always@(posedge adc_clk or negedge adc_rst_n)
begin
	if(adc_rst_n == 1'b0)
		adc_buf_data <= 16'd0;
	else
		adc_buf_data <= {4'b0000, adc_data};
end

/* 边沿检测逻辑 - 存储前一个ADC数据用于边沿检测 */
always@(posedge adc_clk or negedge adc_rst_n)
begin
	if(adc_rst_n == 1'b0)
		adc_data_prev <= 16'd0;
	else
		adc_data_prev <= {4'b0000, adc_data};
end

/* 触发条件检测 */
assign trigger_condition = trigger_enable_d2 && 
                          (trigger_edge_sel_d2 ? 
                           // 下降沿检测：前一个数据 > 阈值 && 当前数据 <= 阈值
                           (adc_data_prev > trigger_threshold_d2 && {4'b0000, adc_data} <= trigger_threshold_d2) :
                           // 上升沿检测：前一个数据 <= 阈值 && 当前数据 > 阈值  
                           (adc_data_prev <= trigger_threshold_d2 && {4'b0000, adc_data} > trigger_threshold_d2));

/* 触发检测标志 */
always@(posedge adc_clk or negedge adc_rst_n)
begin
	if(adc_rst_n == 1'b0)
		trigger_detected <= 1'b0;
	else if(state == S_WAIT_TRIGGER && trigger_condition)
		trigger_detected <= 1'b1;
	else if(state == S_IDLE)
		trigger_detected <= 1'b0;
end

/* 超时计数器逻辑 */
always@(posedge adc_clk or negedge adc_rst_n)
begin
	if(adc_rst_n == 1'b0) begin
		timeout_counter <= 32'd0;
		timeout_occurred <= 1'b0;
	end
	else begin
		case(state)
			S_WAIT_TRIGGER: begin
				if(trigger_condition) begin
					// 检测到触发，清除计数器和超时标志
					timeout_counter <= 32'd0;
					timeout_occurred <= 1'b0;
				end
				else if(timeout_counter >= TIMEOUT_CYCLES) begin
					// 达到超时时间，设置超时标志
					timeout_occurred <= 1'b1;
					timeout_counter <= 32'd0;
				end
				else begin
					// 继续计数
					timeout_counter <= timeout_counter + 1'b1;
				end
			end
			default: begin
				// 其他状态清除计数器和超时标志
				timeout_counter <= 32'd0;
				timeout_occurred <= 1'b0;
			end
		endcase
	end
end


always@(posedge adc_clk or negedge adc_rst_n)
begin
	if(adc_rst_n == 1'b0)
	begin
		state <= S_IDLE;
		wait_cnt <= 8'd0;
		sample_cnt <= 32'd0;
		adc_buf_wr <= 1'b0;
		start_clr <= 1'b0 ;
	end
	else
		case(state)
			S_IDLE:
			begin
			  if (sample_start_d2)
			  begin
				state  <= S_SAMP_WAIT ;
				start_clr <= 1'b1 ;				//clear start register
			  end		    
			end
			S_SAMP_WAIT :
			begin
			  if(start_clr_ack_d2)              //wait ack signal assert
			  begin
			    // 根据触发模式选择下一个状态
			    if(trigger_mode_d2)
			      state <= S_WAIT_TRIGGER;      // 进入触发等待状态
			    else
			      state <= S_SAMPLE;            // 直接进入采样状态
				wait_cnt  <= 32'd0;
				start_clr <= 1'b0 ;
			  end
			  else
			  begin
			  	wait_cnt <= wait_cnt + 32'd1;
			  end			  
			end
			S_WAIT_TRIGGER:
			begin
			  if(trigger_detected || timeout_occurred || !trigger_enable_d2)  // 检测到触发、超时或触发被禁用
			  begin
			    state <= S_SAMPLE;
			  end
			  // 在等待触发期间保持状态，但有超时保护
			end
			S_SAMPLE:
			begin
				if(sample_cnt == sample_len_d2)
				begin
					sample_cnt <= 32'd0;
					adc_buf_wr <= 1'b0;
					state <= S_IDLE;
				end
				else
				begin
					sample_cnt <= sample_cnt + 32'd1;
					adc_buf_wr <= 1'b1;
				end
				
			end		
			default:
				state <= S_IDLE;
		endcase
end



/*
* Instantiate async fifo by using Xilinx parameterized Macros. For ultrasclae, refer to ug974, for 7 series ug953
* write and read depth is 1024, write and read data width is 16 
*/
xpm_fifo_async #(
   .CDC_SYNC_STAGES      (2),        
   .DOUT_RESET_VALUE     ("1"),      
   .ECC_MODE             ("no_ecc"), 
   .FIFO_MEMORY_TYPE     ("auto"),   
   .FIFO_READ_LATENCY    (1),        
   .FIFO_WRITE_DEPTH     (1024),     
   .FULL_RESET_VALUE     (0),        
   .PROG_EMPTY_THRESH    (10),       
   .PROG_FULL_THRESH     (10),       
   .RD_DATA_COUNT_WIDTH  (11),       
   .READ_DATA_WIDTH      (16),        
   .READ_MODE            ("std"),    
   .RELATED_CLOCKS       (0),        
   .USE_ADV_FEATURES     ("0707"),   
   .WAKEUP_TIME          (0),        
   .WRITE_DATA_WIDTH     (16),        
   .WR_DATA_COUNT_WIDTH  (11)        
)
xpm_fifo_async_inst (
   .rst            (~adc_rst_n),
   .wr_clk         (adc_clk),
   .wr_en          (adc_buf_wr),
   .din            (adc_buf_data),
   .rd_clk         (M_AXIS_CLK),
   .rd_en          (adc_buf_rd),
   .dout           (M_AXIS_tdata),
   .empty          (empty),
   .full           (),
   .almost_empty   (),
   .almost_full    (),
   .wr_data_count  (),
   .rd_data_count  (),    
   .prog_empty     (),
   .prog_full      (),    
   .data_valid     (),
   .dbiterr        (),
   .sbiterr        (),
   .overflow       (),
   .underflow      (),
   .wr_ack         (),   
   .wr_rst_busy    (),   
   .rd_rst_busy    (),
   .injectdbiterr  (1'b0),
   .injectsbiterr  (1'b0),   
   .sleep          (1'b0)   
   );


/* When axis slave interface ready and fifo is not empty, read fifo data */
assign adc_buf_rd = M_AXIS_tready & ~empty ;

always@(posedge M_AXIS_CLK or negedge M_AXIS_RSTN)
begin
	if(M_AXIS_RSTN == 1'b0)
		adc_buf_rd_d0 <= 1'b0;
	else 
	    adc_buf_rd_d0 <= adc_buf_rd ;
end
/* fifo data is one clock cycle later than read enable, 
When read signal and axis ready signal valid at the same time, 
enable fifo read data */
always@(posedge M_AXIS_CLK or negedge M_AXIS_RSTN)
begin
	if(M_AXIS_RSTN == 1'b0)
		tvalid_en <= 1'b0;
	else if (adc_buf_rd_d0 & ~M_AXIS_tready)
	    tvalid_en <= 1'b1 ;
	else if (M_AXIS_tready)
	    tvalid_en <= 1'b0;
end
/* Async data to sync clock domain */
always@(posedge M_AXIS_CLK or negedge M_AXIS_RSTN)
begin
	if(M_AXIS_RSTN == 1'b0)
	begin
		dma_len_d0   <= 32'd0 ;
		dma_len_d1   <= 32'd0 ;
		dma_len_d2   <= 32'd0 ;
	end	
	else 
	begin
         dma_len_d0   <= sample_len ;
         dma_len_d1   <= dma_len_d0 ;
         dma_len_d2   <= dma_len_d1 ;
     end    
end

/* axis interface data counter */
always@(posedge M_AXIS_CLK or negedge M_AXIS_RSTN)
begin
	if(M_AXIS_RSTN == 1'b0)
		dma_cnt <= 32'd0;
	else if (M_AXIS_tvalid & ~M_AXIS_tlast)
	    dma_cnt <= dma_cnt + 1'b1 ;
	else if (M_AXIS_tvalid & M_AXIS_tlast)
	    dma_cnt <= 32'd0 ;
end


assign M_AXIS_tvalid =  M_AXIS_tready & (tvalid_en | adc_buf_rd_d0)  ;
assign M_AXIS_tkeep  = 2'b11 ;
assign M_AXIS_tlast  = M_AXIS_tvalid & (dma_cnt == dma_len_d2 - 1) ;


endmodule