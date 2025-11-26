`timescale 1ns / 1ps

module iir_biquad_df1 (
    input  wire        clk,
    input  wire        rst_n,
    
    // 数据流接口
    input  wire        din_valid,
    input  wire signed [15:0] din,
    output reg         dout_valid,
    output reg  signed [15:0] dout,

    // 系数接口 (Q2.14 格式: 1位符号, 1位整数, 14位小数)
    // 范围: -2.0 到 +1.999...
    // 由 AXI GPIO 或 VIO 驱动
    input  wire signed [15:0] b0,
    input  wire signed [15:0] b1,
    input  wire signed [15:0] b2,
    input  wire signed [15:0] a1,
    input  wire signed [15:0] a2
);

    // -------------------------------------------------------------------------
    // Direct Form I 结构 (适合定点实现，中间节点不易溢出)
    // 差分方程: y[n] = b0*x[n] + b1*x[n-1] + b2*x[n-2] - a1*y[n-1] - a2*y[n-2]
    // -------------------------------------------------------------------------

    // 1. 延迟线 (Delay Line)
    reg signed [15:0] x_d1, x_d2;
    reg signed [15:0] y_d1, y_d2; // 注意：这里存的是截断后的输出反馈

    // 2. 乘法器输出 (32位 = 16位数据 * 16位系数)
    // 格式: Q1.15 * Q2.14 = Q3.29 (符号位扩展后)
    reg signed [31:0] mult_b0, mult_b1, mult_b2;
    reg signed [31:0] mult_a1, mult_a2;

    // 3. 累加器 (增加位宽防止溢出)
    reg signed [35:0] acc_sum; 

    // -------------------------------------------------------------------------
    // 流水线 Stage 1: 乘法运算
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            mult_b0 <= 0; mult_b1 <= 0; mult_b2 <= 0;
            mult_a1 <= 0; mult_a2 <= 0;
            x_d1 <= 0; x_d2 <= 0;
            y_d1 <= 0; y_d2 <= 0;
        end else if (din_valid) begin
            // 更新输入延迟线
            x_d1 <= din;
            x_d2 <= x_d1;
            
            // 更新输出延迟线 (反馈)
            y_d1 <= dout;
            y_d2 <= y_d1;

            // 执行乘法
            mult_b0 <= din  * b0;
            mult_b1 <= x_d1 * b1;
            mult_b2 <= x_d2 * b2;
            mult_a1 <= y_d1 * a1;
            mult_a2 <= y_d2 * a2;
        end
    end

    // -------------------------------------------------------------------------
    // 流水线 Stage 2: 累加与截断
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            acc_sum <= 0;
            dout    <= 0;
            dout_valid <= 0;
        end else if (din_valid) begin
            // 累加所有项
            // 注意 IIR 反馈项通常是减法: y[n] = ... - a1*y[n-1] - a2*y[n-2]
            // 但如果系数 a1, a2 已经是负值，则用加法。
            // 标准公式通常写为: H(z) = (b0 + b1 z^-1 + b2 z^-2) / (1 + a1 z^-1 + a2 z^-2)
            // 对应的时域方程: y[n] = b0*x[n] + ... - a1*y[n-1] - ...
            // 这里假设输入的 a1, a2 是分母系数，因此需要减去。
            
            acc_sum <= mult_b0 + mult_b1 + mult_b2 - mult_a1 - mult_a2;

            // 截断输出
            // 乘法结果是 Q3.29 (假设数据 Q1.15, 系数 Q2.14)
            // 我们需要还原回 Q1.15
            // 需要右移 14 位 (去掉系数的小数部分)
            // 并进行饱和处理 (Saturation) 防止溢出翻转
            
            // 饱和处理 (Saturation Logic)
            // 检查高位 [35:29] 是否全为 0 (正数未溢出) 或全为 1 (负数未溢出)
            if (acc_sum[35:29] == 7'b0000000 || acc_sum[35:29] == 7'b1111111) begin
                dout <= acc_sum[29:14]; // 未溢出，正常截断
            end else begin
                if (acc_sum[35] == 1'b0) begin
                    dout <= 16'h7FFF;   // 正向溢出 -> 钳位到最大正数
                end else begin
                    dout <= 16'h8000;   // 负向溢出 -> 钳位到最小负数
                end
            end
            
            dout_valid <= 1'b1;
        end else begin
            dout_valid <= 1'b0;
        end
    end

endmodule
