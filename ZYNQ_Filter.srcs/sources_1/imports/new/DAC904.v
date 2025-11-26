module DAC904(
    input wire clk,           // 时钟输入
    output reg [13:0] dac_data // 14位DAC数据输出
);

// 每个时钟周期计数器+1
always @(posedge clk) begin
    if (dac_data == 14'h3FFF) begin
        dac_data <= 14'h0000;  // 达到最大值后归零
    end else begin
        dac_data <= dac_data + 14'd1000;  // 正常情况+1
    end
end

endmodule