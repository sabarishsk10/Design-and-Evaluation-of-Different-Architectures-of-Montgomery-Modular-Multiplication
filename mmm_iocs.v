module mmm_iocs (
    input        clk,
    input        reset,
    input        input_rdy,
    input  [7:0] A,
    input  [7:0] B,
    input  [7:0] N,
    output reg [10:0] s,
    output reg        done
);
    reg [1:0] state;
    reg [7:0] areg, breg, nreg, sreg;
    reg [10:0] ss, sc;
    reg [15:0] cnt;
    reg cin;

    wire ai = areg[0];
    wire q  = ss[0] ^ sc[0] ^ (ai & breg[0]);
    wire [10:0] opB = ai ? {3'b000, breg} : 11'b0;
    wire [10:0] opN = q  ? {3'b000, nreg} : 11'b0;

    // CSA-1: SS + SC + Ai*B
    wire [10:0] s1 = ss ^ sc ^ opB;
    wire [10:0] m1 = (ss & sc) | (ss & opB) | (sc & opB);
    wire [10:0] c1 = {m1[9:0], 1'b0};

    // CSA-2: previous result + q*N; right shift is folded into the outputs.
    wire [10:0] s2 = s1 ^ c1 ^ opN;
    wire [10:0] m2 = (s1 & c1) | (s1 & opN) | (c1 & opN);
    wire [10:0] ss_n = {1'b0, s2[10:1]};
    wire [10:0] sc_n = m2;

    // 8-bit serial CPA conversion (one chunk for the fixed 8-bit design).
    wire [8:0] cpa = {1'b0, ss[7:0]} + {1'b0, sc[7:0]} + {8'b0, cin};
    wire [2:0] hi = ss[10:8] + sc[10:8] + cpa[8];
    wire [15:0] cat = {cpa[7:0], sreg};
    wire [7:0] sreg_n = cat[15:8];

    always @(posedge clk) begin
        if (reset) begin
            state <= 2'd0;
            done  <= 1'b0;
            s     <= 11'd0;
        end
        else begin
            case (state)
                2'd0: begin
                    if (input_rdy) begin
                        done  <= 1'b0;
                        state <= 2'd1;
                    end
                end

                2'd1: begin
                    areg  <= A;
                    breg  <= B;
                    nreg  <= N;
                    ss    <= 11'd0;
                    sc    <= 11'd0;
                    sreg  <= 8'd0;
                    cnt   <= 16'd0;
                    cin   <= 1'b0;
                    state <= 2'd2;
                end

                2'd2: begin
                    ss   <= ss_n;
                    sc   <= sc_n;
                    areg <= areg >> 1;
                    cnt  <= cnt + 1'b1;
                    if (cnt == 16'd9) begin
                        cnt   <= 16'd0;
                        state <= 2'd3;
                    end
                end

                2'd3: begin
                    sreg <= sreg_n;
                    cin  <= cpa[8];
                    ss   <= ss >> 8;
                    sc   <= sc >> 8;
                    cnt  <= cnt + 1'b1;
                    if (cnt == 16'd0) begin
                        s     <= {hi, sreg_n};
                        done  <= 1'b1;
                        state <= 2'd0;
                    end
                end

                default: state <= 2'd0;
            endcase
        end
    end
endmodule

`timescale 1ns/1ps
