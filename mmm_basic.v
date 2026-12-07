module mmm_basic (
    input        clk,
    input        reset,
    input        input_rdy,
    input  [7:0] A,
    input  [7:0] B,
    input  [7:0] N,
    output reg [7:0] s,
    output reg       done
);
    reg [1:0] state;
    reg [7:0] areg, breg, nreg;
    reg [8:0] S;
    reg [15:0] cnt;

    wire q = S[0] ^ (areg[0] & breg[0]);
    wire [9:0] sum = {1'b0, S}
                   + (areg[0] ? {2'b00, breg} : 10'b0)
                   + (q       ? {2'b00, nreg} : 10'b0);

    always @(posedge clk) begin
        if (reset) begin
            state <= 2'd0;
            done  <= 1'b0;
            s     <= 8'd0;
        end
        else begin
            case (state)
                2'd0: begin
                    if (input_rdy) begin
                        done  <= 1'b0;
                        areg  <= A;
                        breg  <= B;
                        nreg  <= N;
                        S     <= 9'd0;
                        cnt   <= 16'd0;
                        state <= 2'd1;
                    end
                end

                2'd1: begin
                    S    <= sum[9:1];
                    areg <= areg >> 1;
                    cnt  <= cnt + 1'b1;
                    if (cnt == 16'd7)
                        state <= 2'd2;
                end

                2'd2: begin
                    s     <= (S >= {1'b0, nreg}) ?
                             (S - {1'b0, nreg}) : S[7:0];
                    done  <= 1'b1;
                    state <= 2'd0;
                end

                default: state <= 2'd0;
            endcase
        end
    end
endmodule

`timescale 1ns/1ps
//============================================================================
// 8-bit IOCS Montgomery Multiplier - Algorithm 2 / Figure 2 and Figure 6
// Binary A, B and N; carry-save intermediate result; final serial CPA.
// Result: s is congruent to A*B*2^(-10) modulo N, with s < 2N.
// Inputs: 0 <= A,B < 2N; N is odd and N < 256.
//============================================================================
