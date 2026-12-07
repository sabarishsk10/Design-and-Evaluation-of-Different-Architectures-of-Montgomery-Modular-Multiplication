module mmm_aocs (
    input        clk,
    input        reset,
    input        input_rdy,
    input  [8:0] AS,
    input  [8:0] AC,
    input  [8:0] BS,
    input  [8:0] BC,
    input  [7:0] N,
    output reg [10:0] SS_out,
    output reg [10:0] SC_out,
    output reg        done
);
    reg [1:0] state;
    reg [8:0] asr, acr, bsr, bcr;
    reg [7:0] nreg;
    reg [10:0] ss, sc;
    reg [15:0] cnt;
    reg cf;

    // BRFA: serially converts the A carry-save pair into multiplier bits.
    wire ai   = asr[0] ^ acr[0] ^ cf;
    wire cf_n = (asr[0] & acr[0]) | (asr[0] & cf) | (acr[0] & cf);

    wire q = ss[0] ^ sc[0] ^ (ai & (bsr[0] ^ bcr[0]));
    wire [10:0] opBS = ai ? {2'b00, bsr} : 11'b0;
    wire [10:0] opBC = ai ? {2'b00, bcr} : 11'b0;
    wire [10:0] opN  = q  ? {3'b000, nreg} : 11'b0;

    // CSA-1
    wire [10:0] s1 = ss ^ sc ^ opBS;
    wire [10:0] m1 = (ss & sc) | (ss & opBS) | (sc & opBS);
    wire [10:0] c1 = {m1[9:0], 1'b0};

    // CSA-2
    wire [10:0] s2 = s1 ^ c1 ^ opBC;
    wire [10:0] m2 = (s1 & c1) | (s1 & opBC) | (c1 & opBC);
    wire [10:0] c2 = {m2[9:0], 1'b0};

    // CSA-3; the right shift is integrated into the carry-save result.
    wire [10:0] s3 = s2 ^ c2 ^ opN;
    wire [10:0] m3 = (s2 & c2) | (s2 & opN) | (c2 & opN);
    wire [10:0] ss_n = {1'b0, s3[10:1]};
    wire [10:0] sc_n = m3;

    always @(posedge clk) begin
        if (reset) begin
            state  <= 2'd0;
            done   <= 1'b0;
            SS_out <= 11'd0;
            SC_out <= 11'd0;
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
                    asr   <= AS;
                    acr   <= AC;
                    bsr   <= BS;
                    bcr   <= BC;
                    nreg  <= N;
                    ss    <= 11'd0;
                    sc    <= 11'd0;
                    cnt   <= 16'd0;
                    cf    <= 1'b0;
                    state <= 2'd2;
                end

                2'd2: begin
                    ss   <= ss_n;
                    sc   <= sc_n;
                    asr  <= asr >> 1;
                    acr  <= acr >> 1;
                    cf   <= cf_n;
                    cnt  <= cnt + 1'b1;
                    if (cnt == 16'd9) begin
                        SS_out <= ss_n;
                        SC_out <= sc_n;
                        done   <= 1'b1;
                        state  <= 2'd0;
                    end
                end

                default: state <= 2'd0;
            endcase
        end
    end
endmodule

`timescale 1ns/1ps
//============================================================================
// 8-bit Basic Montgomery Multiplier - Algorithm 1 / Figure 1
// Result: s = A * B * 2^(-8) mod N
// Inputs: 0 <= A,B < N; N is odd and N > 1.
//============================================================================
