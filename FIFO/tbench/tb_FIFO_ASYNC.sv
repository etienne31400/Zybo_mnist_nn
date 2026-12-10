`timescale 1ns/1ps

// =============================================================================
// Testbench rapide pour FIFO_ASYNC (VHDL)
//  - 2 horloges non multiples (100 MHz ecriture / ~27 MHz lecture)
//  - donnees = compteur incremental, verifiees a la lecture (ordre, perte, doublon)
//  - phase 1 : remplissage jusqu'a full, wr_en maintenu  -> test overflow
//  - phase 2 : vidage jusqu'a empty, rd_en maintenu      -> test underflow
//  - phases 3-5 : trafic aleatoire avec differents debits
// =============================================================================
module tb_fifo_async;

  localparam int  DW        = 16;
  localparam int  SIZE      = 16;
  localparam real WR_PERIOD = 10.0;  // 100 MHz
  localparam real RD_PERIOD = 37.0;  // ~27 MHz (non multiple)

  // ---------------------------------------------------------------------------
  // Signaux
  // ---------------------------------------------------------------------------
  logic          wr_clk = 0, rd_clk = 0;
  logic          rst    = 1;
  logic          wr_en  = 0, rd_en = 0;
  logic [DW-1:0] din    = '0;
  logic [DW-1:0] dout;
  logic          full, empty;

  always #(WR_PERIOD/2) wr_clk = ~wr_clk;
  always #(RD_PERIOD/2) rd_clk = ~rd_clk;

  // ---------------------------------------------------------------------------
  // DUT
  // ---------------------------------------------------------------------------
  FIFO_ASYNC #(
    .g_DATA_WIDTH (DW),
    .g_FIFO_SIZE  (SIZE)
  ) dut (
    .RD_CLK_i        (rd_clk),
    .WR_CLK_i        (wr_clk),
    .RST_ASYNC_i     (rst),
    .RD_EN_RD_i      (rd_en),
    .DATA_OUT_RD_o   (dout),
    .DATA_IN_WR_i    (din),
    .WR_EN_WR_i      (wr_en),
    .FIFO_FULL_WR_o  (full),
    .FIFO_EMPTY_RD_o (empty)
  );

  // ---------------------------------------------------------------------------
  // Clocking blocks : echantillonnage juste avant le front (#1step),
  // pilotage 1 ns apres le front -> pas de race avec le DUT
  // ---------------------------------------------------------------------------
  clocking wcb @(posedge wr_clk);
    default input #1step output #1;
    input  full;
    output wr_en, din;
  endclocking

  clocking rcb @(posedge rd_clk);
    default input #1step output #1;
    input  empty, dout;
    output rd_en;
  endclocking

  // ---------------------------------------------------------------------------
  // Scoreboard / controle
  // ---------------------------------------------------------------------------
  logic [DW-1:0] exp_q[$];          // donnees ecrites, en attente de lecture
  int            wr_rate  = 0;      // probabilite (%) de wr_en a chaque cycle
  int            rd_rate  = 0;      // probabilite (%) de rd_en a chaque cycle
  int            wr_count = 0;      // ecritures acceptees
  int            rd_count = 0;      // lectures verifiees
  int            errors   = 0;
  bit            run      = 0;

  // etat interne des drivers
  bit            wr_en_q  = 0;
  logic [DW-1:0] wr_data  = '0;
  bit            rd_en_q  = 0;
  bit            rd_pend  = 0;      // une lecture a ete acceptee au front precedent
  logic [DW-1:0] rd_exp;

  // ---------------------------------------------------------------------------
  // Driver + moniteur ecriture
  // ---------------------------------------------------------------------------
  initial begin : wr_driver
    wait (run);
    forever begin
      @(wcb);
      // l'ecriture presentee au cycle precedent est-elle acceptee sur ce front ?
      if (wr_en_q && !wcb.full) begin
        exp_q.push_back(wr_data);
        wr_count++;
        wr_data++;
      end
      wr_en_q    = ($urandom_range(99) < wr_rate);
      wcb.wr_en <= wr_en_q;
      wcb.din   <= wr_data;
    end
  end

  // ---------------------------------------------------------------------------
  // Driver + moniteur lecture (donnee disponible 1 cycle apres acceptation)
  // ---------------------------------------------------------------------------
  initial begin : rd_driver
    wait (run);
    forever begin
      @(rcb);
      // verification de la lecture acceptee au front precedent
      if (rd_pend) begin
        if (rcb.dout !== rd_exp) begin
          errors++;
          $error("[%0t] Donnee lue = 0x%0h, attendu = 0x%0h", $time, rcb.dout, rd_exp);
        end
        rd_count++;
      end
      // la lecture presentee au cycle precedent est-elle acceptee sur ce front ?
      rd_pend = rd_en_q && !rcb.empty;
      if (rd_pend) begin
        if (exp_q.size() == 0) begin
          errors++;
          $error("[%0t] UNDERFLOW : lecture acceptee alors qu'aucune donnee n'a ete ecrite", $time);
          rd_pend = 0;
        end else begin
          rd_exp = exp_q.pop_front();
        end
      end
      rd_en_q    = ($urandom_range(99) < rd_rate);
      rcb.rd_en <= rd_en_q;
    end
  end

  // ---------------------------------------------------------------------------
  // Utilitaires
  // ---------------------------------------------------------------------------
  task automatic check(bit cond, string msg);
    if (cond) $display("  OK   : %s", msg);
    else begin
      errors++;
      $error("  FAIL : %s", msg);
    end
  endtask

  task automatic run_phase(string name, int w, int r, int n);
    int target;
    $display("[%0t] %s (wr %0d%%, rd %0d%%, %0d lectures)", $time, name, w, r, n);
    target  = rd_count + n;
    wr_rate = w;
    rd_rate = r;
    wait (rd_count >= target);
  endtask

  // ---------------------------------------------------------------------------
  // Sequence de test
  // ---------------------------------------------------------------------------
  initial begin
    $display("==== tb_fifo_async : DW=%0d SIZE=%0d ====", DW, SIZE);

    // Reset, relache a un instant quelconque
    repeat (5) @(posedge rd_clk);
    #3.3 rst = 0;
    repeat (10) @(posedge rd_clk);
    check(empty === 1'b1 && full === 1'b0, "apres reset : empty=1, full=0");
    run = 1;

    // Phase 1 : remplissage, wr_en maintenu alors que la FIFO est pleine
    $display("[%0t] Phase 1 : remplissage jusqu'a full", $time);
    wr_rate = 100; rd_rate = 0;
    wait (full === 1'b1);
    repeat (50) @(posedge wr_clk);
    check(wr_count == SIZE,
          $sformatf("phase 1 : %0d ecritures acceptees (attendu %0d)", wr_count, SIZE));

    // Phase 2 : vidage, rd_en maintenu alors que la FIFO est vide
    $display("[%0t] Phase 2 : vidage jusqu'a empty", $time);
    wr_rate = 0; rd_rate = 100;
    wait (rd_count == SIZE);
    repeat (50) @(posedge rd_clk);
    check(rd_count == SIZE,
          $sformatf("phase 2 : %0d lectures (attendu %0d)", rd_count, SIZE));
    check(empty === 1'b1, "phase 2 : empty=1 en fin de vidage");

    // Phases aleatoires
    run_phase("Phase 3 : trafic aleatoire",               50,  50, 2000);
    run_phase("Phase 4 : ecriture et lecture continues", 100, 100, 2000);
    run_phase("Phase 5 : ecriture lente",                 20, 100, 1000);
    run_phase("Phase 6 : lecture lente",                 100,  20, 1000);

    // Vidage final
    $display("[%0t] Vidage final", $time);
    wr_rate = 0; rd_rate = 100;
    wait (rd_count == wr_count);
    repeat (20) @(posedge rd_clk);
    check(exp_q.size() == 0, "toutes les donnees ecrites ont ete relues");

    // Bilan
    $display("==============================================");
    $display(" Ecritures : %0d   Lectures : %0d", wr_count, rd_count);
    if (errors == 0) $display(" RESULTAT : PASS");
    else             $display(" RESULTAT : FAIL (%0d erreurs)", errors);
    $display("==============================================");
    $finish;
  end

  // Watchdog
  initial begin
    #2ms;
    $fatal(1, "TIMEOUT : la simulation n'a pas termine (FIFO bloquee ?)");
  end

endmodule