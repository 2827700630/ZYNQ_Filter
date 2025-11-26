`timescale 1ns / 1ps

module ad9233_interface (
    input  wire        sys_clk,      // FPGA 系统时钟 125MHz (用于后端处理)
    input  wire        adc_clk_in,   // 来自 AD9233 的 DCO 时钟 (用于前端采样)
    input  wire        rst_n,        // 低电平复位
    
    // 物理接口 (连接到 FPGA 管脚)
    input  wire [11:0] adc_data_in,  // 来自 AD9233 的 D0-D11
    input  wire        adc_or_in,    // 来自 AD9233 的 Out-of-Range 指示 (可选)
    
    // 用户接口 (连接到 FPGA 内部逻辑)
    output wire [15:0] adc_data_out, // 转换后的 16位补码数据
    output wire        adc_data_valid,
    output wire        adc_over_range // 溢出标志
);

    // -------------------------------------------------------------------------
    // 1. 输入时钟缓冲 (BUFG)
    // -------------------------------------------------------------------------
    wire adc_clk_buf;
    BUFG bufg_inst (
        .I(adc_clk_in),
        .O(adc_clk_buf)
    );

    // -------------------------------------------------------------------------
    // 2. 输入采样 (在 ADC 时钟域)
    // AD9233 数据通常在 DCO 边沿对齐或中心对齐。
    // 如果是边沿对齐，可能需要 IDELAY 或反相时钟采样。
    // 这里假设时序满足直接采样，或通过约束调整。
    // -------------------------------------------------------------------------
    reg [11:0] adc_raw_d;
    reg        adc_or_d;

    always @(posedge adc_clk_buf) begin
        adc_raw_d <= adc_data_in;
        adc_or_d  <= adc_or_in;
    end

    // -------------------------------------------------------------------------
    // 3. 数据格式转换 (在 ADC 时钟域)
    // SCLK=0V -> Offset Binary。
    // -------------------------------------------------------------------------
    reg [11:0] adc_2s_comp;
    
    always @(posedge adc_clk_buf) begin
        // 恢复 MSB 反转 (Offset Bin -> 2's Comp)
        adc_2s_comp <= {~adc_raw_d[11], adc_raw_d[10:0]};
    end

    // -------------------------------------------------------------------------
    // 4. 跨时钟域处理 (ADC Clock -> System Clock)
    // 使用 XPM_FIFO_ASYNC 进行安全的数据传输
    // -------------------------------------------------------------------------
    
    // 准备写入 FIFO 的数据 (扩展到 16位 MSB Aligned)
    wire [15:0] fifo_din;
    assign fifo_din = {adc_2s_comp, 4'b0000};

    // FIFO 输出信号
    wire [15:0] fifo_dout;
    wire        fifo_empty;
    wire        fifo_rd_en;

    // 只要 FIFO 不空就一直读
    assign fifo_rd_en = !fifo_empty;
    
    // 输出赋值
    assign adc_data_out   = fifo_dout;
    assign adc_data_valid = fifo_rd_en;
    
    // 溢出标志需要同步到 sys_clk 域 (简单打两拍)
    reg [1:0] or_sync;
    always @(posedge sys_clk) begin
        or_sync <= {or_sync[0], adc_or_d};
    end
    assign adc_over_range = or_sync[1];

    // XPM_FIFO_ASYNC 实例化
    // 需要在 Project Settings -> IP -> Repository 中确保 XPM 库可用 (Vivado 默认支持)
    xpm_fifo_async #(
        .CDC_SYNC_STAGES(2),
        .DOUT_RESET_VALUE("0"),
        .ECC_MODE("no_ecc"),
        .FIFO_MEMORY_TYPE("auto"),
        .FIFO_READ_LATENCY(1),
        .FIFO_WRITE_DEPTH(16),        // 深度 16 足够缓冲相位差异
        .FULL_RESET_VALUE(0),
        .PROG_EMPTY_THRESH(10),
        .PROG_FULL_THRESH(10),
        .RD_DATA_COUNT_WIDTH(1),
        .READ_DATA_WIDTH(16),
        .READ_MODE("std"),
        .RELATED_CLOCKS(0),           // 两个时钟频率相同但相位不同，视为异步
        .SIM_ASSERT_CHK(0),
        .USE_ADV_FEATURES("0707"),
        .WAKEUP_TIME(0),
        .WRITE_DATA_WIDTH(16),
        .WR_DATA_COUNT_WIDTH(1)
    ) xpm_fifo_async_inst (
        .rst        (!rst_n),
        .wr_clk     (adc_clk_buf),
        .wr_en      (1'b1),           // ADC 数据持续有效
        .din        (fifo_din),
        
        .rd_clk     (sys_clk),
        .rd_en      (fifo_rd_en),
        .dout       (fifo_dout),
        .empty      (fifo_empty),
        
        // 未使用端口
        .full       (),
        .overflow   (),
        .wr_rst_busy(),
        .rd_rst_busy(),
        .wr_data_count(),
        .rd_data_count(),
        .sleep      (1'b0),
        .injectsbiterr(1'b0),
        .injectdbiterr(1'b0),
        .prog_empty (),
        .prog_full  (),
        .dbiterr    (),
        .sbiterr    (),
        .underflow  ()
    );

endmodule
