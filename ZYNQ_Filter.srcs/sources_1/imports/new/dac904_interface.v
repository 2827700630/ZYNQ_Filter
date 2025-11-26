`timescale 1ns / 1ps

module dac904_interface (
    input  wire        clk,          // 系统时钟 125MHz
    input  wire        rst_n,        // 低电平复位
    
    // 用户接口 (来自 FPGA 内部逻辑)
    input  wire [15:0] dac_data_in, // 16位补码数据输入
    input  wire        dac_data_valid,
    
    // 物理接口 (连接到 DAC904 管脚)
    output wire [13:0] dac_data_out, // D0-D13
    output wire        dac_clk_out,  // 输出给 DAC 的时钟
    output wire        dac_wrt_out   // (可选) 部分 DAC 需要写使能，DAC904 主要是 CLK 驱动
);

    // -------------------------------------------------------------------------
    // 1. 数据截断与格式转换
    // 输入: 16位补码 (假设 LSB 对齐符号扩展，或者 MSB 对齐)
    // DAC904: 14位并行输入。
    // 格式: DAC904 通常接受无符号 (Straight Binary) 或 偏移二进制 (Offset Binary)。
    // 假设 DAC904 配置为 Offset Binary (常见模式)。
    // 转换: 补码 -> 偏移二进制 (反转 MSB)。
    // -------------------------------------------------------------------------
    reg [13:0] dac_code_internal;
    
    always @(posedge clk) begin
        if (!rst_n) begin
            dac_code_internal <= 14'd8192; // 中点 (0V)
        end else if (dac_data_valid) begin
            // 假设输入是 LSB 对齐的 16位补码 (bit 15 是符号位)
            // 我们取低 14 位，并处理符号
            // 截断策略：直接取 [13:0] ? 不行，符号位在 [15]。
            // 正确做法：取 [13:0] 并反转 [13] (如果输入是 14位补码扩展来的)
            // 如果输入幅度很大占满 16位，则应取 [15:2]。
            
            // 假设输入信号已经调整到适合 14位 的幅度范围
            // 简单截断高 14 位 (丢弃低 2 位) 以保留最大动态范围
            // 输入: [15:0] 补码 (Two's Complement)
            // 输出: [13:0] 标准二进制 (Straight Binary)
            
            // 修正回滚：恢复 MSB 反转。
            // 因为 FPGA 内部是补码 (0V=0x0000)，DAC 是标准二进制 (0V=0x2000)。
            // 必须反转 MSB 才能正确映射中点。
            // 取高14位 [15:2]，并反转最高位 [15]
            
            dac_code_internal <= {~dac_data_in[15], dac_data_in[14:2]}; 
        end
    end

    // -------------------------------------------------------------------------
    // 2. 输出寄存 (IOB Packing)
    // 强制将寄存器放入 IOB，确保所有数据位严格对齐，减少时钟偏斜(Skew)
    // -------------------------------------------------------------------------
    (* IOB = "TRUE" *) reg [13:0] dac_data_reg;

    always @(posedge clk) begin
        if (!rst_n) begin
            dac_data_reg <= 14'd8192;
        end else begin
            dac_data_reg <= dac_code_internal;
        end
    end

    assign dac_data_out = dac_data_reg;

    // -------------------------------------------------------------------------
    // 3. 时钟输出 (ODDR)
    // 使用 ODDR 原语转发时钟，确保时钟与数据的相位关系固定且低抖动。
    // 通常 DAC 在时钟上升沿采样，为了保证建立保持时间，
    // 我们可以输出一个与数据“同相”的时钟（DAC端可能需要调整相位），
    // 或者输出反相时钟（让 DAC 在数据稳定中心采样）。
    // 这里输出同相时钟，若有时序问题可在顶层加 ODELAY 或反转时钟。
    // -------------------------------------------------------------------------
    ODDR #(
        .DDR_CLK_EDGE("OPPOSITE_EDGE"), // "OPPOSITE_EDGE" or "SAME_EDGE"
        .INIT(1'b0),
        .SRTYPE("SYNC")
    ) ODDR_inst (
        .Q(dac_clk_out),   // 输出到管脚的时钟
        .C(clk),           // FPGA 内部时钟
        .CE(1'b1),
        .D1(1'b1),         // 上升沿输出 1
        .D2(1'b0),         // 下降沿输出 0
        .R(1'b0),
        .S(1'b0)
    );
    
    assign dac_wrt_out = dac_clk_out; // 如果需要 WRT 信号，通常与 CLK 相同

endmodule
