module mmm_iocs_new #(
    parameter K = 8
)(
    input                   clk,
    input                   reset,
    input                   input_rdy,
    input      [K-1:0]      A,
    input      [K-1:0]      B,
    input      [K-1:0]      N,
    output reg [K+5:0]      s,
    output reg              done
);
    localparam W = K + 6;

    // Explicit signed bounds for iteration index i (starts at -1)
    localparam signed [15:0] I_INIT  = -16'sd1;
    localparam signed [15:0] I_MAXM1 = K + 3;
    localparam signed [15:0] I_MAX   = K + 4;

    localparam IDLE        = 3'd0;
    localparam LOAD        = 3'd1;
    localparam PREP_MERGE  = 3'd2;
    localparam ITERATE     = 3'd3;
    localparam FINAL_MERGE = 3'd4;

    reg [2:0]         state;
    reg [K-1:0]       a_shift;
    reg [W-1:0]       b_hat;
    reg [W-1:0]       n_hat;
    reg [W-1:0]       d_hat;
    reg [W-1:0]       ss;
    reg [W-1:0]       sc;
    reg               a_hat;
    reg               q_hat;
    reg signed [15:0] i;

    //--------------------------------------------------------------------------
    // Operand pre-transformation (Kuang et al., Eq. 4):
    //   N_hat = N + 1   if N[1:0] == 2'b11
    //         = 3*N + 1 if N[1:0] == 2'b01
    //   B_hat = B << 3
    //--------------------------------------------------------------------------
    wire [W-1:0] n_ext       = {{(W-K){1'b0}}, N};
    wire [W-1:0] n_times3    = (n_ext << 1) + n_ext;
    wire [W-1:0] n_hat_value = (N[1:0] == 2'b11) ? (n_ext    + {{(W-1){1'b0}}, 1'b1})
                                                 : (n_times3 + {{(W-1){1'b0}}, 1'b1});
    wire [W-1:0] b_hat_value = {{(W-K-3){1'b0}}, B, 3'b000};

    //--------------------------------------------------------------------------
    // Simplified 4-to-1 operand multiplexer SM3:
    //   {a_hat, q_hat} = 00 -> 0, 01 -> N_hat, 10 -> B_hat, 11 -> D_hat
    //--------------------------------------------------------------------------
    reg [W-1:0] x;
    always @(*) begin
        case ({a_hat, q_hat})
            2'b00:   x = {W{1'b0}};
            2'b01:   x = n_hat;
            2'b10:   x = b_hat;
            2'b11:   x = d_hat;
            default: x = {W{1'b0}};
        endcase
    end

    //--------------------------------------------------------------------------
    // Single shared one-level Configurable CSA (CCSA, Kuang et al. Fig. 8b):
    //   alpha = 1 (ITERATE):    1F_CSA -> (SS + SC + x)
    //   alpha = 0 (MERGE):      2H_CSA -> two serial half-adders on (SS, SC)
    //--------------------------------------------------------------------------
    wire         alpha  = (state == ITERATE);
    wire [W-1:0] p1     = ss ^ sc;
    wire [W-1:0] g1     = ss & sc;
    wire [W-1:0] ccsa_z = alpha ? x : {g1[W-2:0], 1'b0};
    wire [W-1:0] ccsa_s = p1 ^ ccsa_z;
    wire [W-1:0] ccsa_c = (alpha ? g1 : {W{1'b0}}) | (p1 & ccsa_z);

    // 2H_CSA outputs (used in PREP_MERGE and FINAL_MERGE)
    wire [W-1:0] merge2_s = ccsa_s;
    wire [W-1:0] merge2_c = {ccsa_c[W-2:0], 1'b0};

    // 1F_CSA + /2 shift outputs (used in ITERATE)
    wire [W-1:0] next_ss  = {1'b0, ccsa_s[W-1:1]};
    wire [W-1:0] next_sc  = ccsa_c;

    // Extra /2 shift when skipping iteration i+1 (total /4 shift)
    wire [W-1:0] jump_ss  = {1'b0, next_ss[W-1:1]};
    wire [W-1:0] jump_sc  = {1'b0, next_sc[W-1:1]};

    //--------------------------------------------------------------------------
    // Skip detector & quotient look-ahead (Kuang et al., Eqs. 5, 7, 8 & Fig. 12)
    //--------------------------------------------------------------------------
    wire q_next1   = ss[1] ^ sc[1] ^ (ss[0] & sc[0]);
    wire q_next2   = ss[2] ^ sc[2] ^ (q_hat & n_hat[2]) ^ (ss[1] & sc[1]);
    wire jump_next = ~(a_shift[0] | (ss[1] ^ sc[1]) | (ss[0] & sc[0]));

    // Zero detector (Zero_D)
    wire sc_is_zero = (sc == {W{1'b0}});

    //--------------------------------------------------------------------------
    // Control FSM
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            state   <= IDLE;
            done    <= 1'b0;
            s       <= {W{1'b0}};
            a_shift <= {K{1'b0}};
            b_hat   <= {W{1'b0}};
            n_hat   <= {W{1'b0}};
            d_hat   <= {W{1'b0}};
            ss      <= {W{1'b0}};
            sc      <= {W{1'b0}};
            a_hat   <= 1'b0;
            q_hat   <= 1'b0;
            i       <= 16'sd0;
        end else begin
            case (state)
                IDLE: if (input_rdy) begin
                    done  <= 1'b0;
                    state <= LOAD;
                end

                // Load operands and seed CCSA inputs with (B_hat, N_hat)
                LOAD: begin
                    a_shift <= A;
                    b_hat   <= b_hat_value;
                    n_hat   <= n_hat_value;
                    ss      <= b_hat_value;
                    sc      <= n_hat_value;
                    a_hat   <= 1'b0;
                    q_hat   <= 1'b0;
                    state   <= PREP_MERGE;
                end

                // Precompute D_hat = B_hat + N_hat via 2H_CSA until SC == 0
                PREP_MERGE: begin
                    if (sc_is_zero) begin
                        d_hat <= ss;
                        ss    <= {W{1'b0}};
                        sc    <= {W{1'b0}};
                        a_hat <= 1'b0;
                        q_hat <= 1'b0;
                        i     <= I_INIT;
                        state <= ITERATE;
                    end else begin
                        ss <= merge2_s;
                        sc <= merge2_c;
                    end
                end

                // Main loop: while (i <= K + 4)
                ITERATE: begin
                    if (jump_next && (i < I_MAX)) begin
                        // Skip iteration i + 1 (only valid when i + 1 <= K + 4)
                        ss      <= jump_ss;
                        sc      <= jump_sc;
                        q_hat   <= q_next2;
                        a_hat   <= a_shift[1];
                        a_shift <= a_shift >> 2;
                        i       <= i + 16'sd2;

                        if (i == I_MAXM1)
                            state <= FINAL_MERGE;
                    end else begin
                        // Normal single step (always taken on final iteration i == K + 4)
                        ss      <= next_ss;
                        sc      <= next_sc;
                        q_hat   <= q_next1;
                        a_hat   <= a_shift[0];
                        a_shift <= a_shift >> 1;
                        i       <= i + 16'sd1;

                        if (i == I_MAX)
                            state <= FINAL_MERGE;
                    end
                end

                // Format conversion: repeat 2H_CSA until SC == 0
                FINAL_MERGE: begin
                    a_hat <= 1'b0;
                    q_hat <= 1'b0;
                    if (sc_is_zero) begin
                        s     <= ss;
                        done  <= 1'b1;
                        state <= IDLE;
                    end else begin
                        ss <= merge2_s;
                        sc <= merge2_c;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule

`timescale 1ns/1ps
//============================================================================
// 8-bit AOCS Montgomery Multiplier - Algorithm 3 / Figure 3 and Figure 9
// A and B are supplied as carry-save pairs: A=AS+AC, B=BS+BC.
// Result is kept in carry-save form: SS_out + SC_out is congruent to
// A*B*2^(-10) modulo N. No final CPA is performed.
//============================================================================
