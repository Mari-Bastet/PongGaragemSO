// Testa o SO pela serial: começa no Pong, sai para o monitor e usa os
// comandos ?, W, M, L, G e P, como uma pessoa faria pelo PuTTY.
`timescale 1ns/1ns
`include "prog.vh"    // gerado pelo build.py: PROG_LEN e PROG_SUM (sw/teste_monitor.asm)
module tb_os;
   localparam DIV = 64;                // clks por bit da serial
   reg clk = 0, rst = 1, rx = 1;
   wire tx; wire [5:0] led_n;
   gar8_soc #(.ROM_FILE("rom.hex"), .CE_DIV(2), .UART_DIV(DIV), .TICK_DIV(400)) dut
     (.clk(clk), .rst(rst), .btn(5'b0), .uart_rx(rx), .uart_tx(tx), .led_n(led_n));
   always #1 clk = ~clk;

   reg [7:0] prog [0:255];
   initial $readmemh("prog.hex", prog);

   // ---- recebe e mostra o que a placa envia ----
   reg [8*16-1:0] ultimos = 0;          // últimos 16 caracteres
   integer i;
   reg [7:0] ch;
   always begin
      @(negedge tx);
      repeat (DIV + DIV/2) @(posedge clk);
      for (i = 0; i < 8; i = i + 1) begin ch[i] = tx; repeat (DIV) @(posedge clk); end
      ultimos = {ultimos[8*15-1:0], ch};
      if (ch == 10) $write("\n"); else if (ch >= 32) $write("%c", ch); else if (ch != 13) $write("<%h>", ch);
   end

   task envia(input [7:0] b);
      integer k;
      begin
         rx = 0; repeat (DIV) @(posedge clk);
         for (k = 0; k < 8; k = k + 1) begin rx = b[k]; repeat (DIV) @(posedge clk); end
         rx = 1; repeat (DIV) @(posedge clk);
      end
   endtask

   // digita um texto (até 16 letras) e aperta Enter
   task digita(input [8*16-1:0] s);
      integer k;
      begin
         for (k = 15; k >= 0; k = k - 1)
            if (s[8*k +: 8] != 0) envia(s[8*k +: 8]);
         envia(13);
      end
   endtask

   // espera os últimos n caracteres serem s
   task espera(input [8*16-1:0] s, input integer n);
      integer t;
      reg [8*16-1:0] mask;
      begin
         mask = ~(~128'b0 << (8*n));
         t = 0;
         while ((ultimos & mask) != (s & mask) && t < 2000000) begin @(posedge clk); t = t + 1; end
         if (t >= 2000000) begin $display("\nFALHA: esperava \"%0s\"", s); $finish; end
      end
   endtask

   integer j;
   initial begin
      repeat (10) @(posedge clk); rst = 0;
      espera("boot\015\012", 6);
      espera("v1\015\012", 4);                  // o SO começou e entrou no Pong

      $display("\n--- tecla: sai do Pong para o monitor");
      envia(13); espera("ajuda)\015\012> ", 10);

      $display("\n--- ? (ajuda)");
      digita("?"); espera("Pong\015\012> ", 8);

      $display("\n--- comando desconhecido");
      digita("X"); espera("\012?\015\012> ", 6);

      $display("\n--- W (grava) e número faltando");
      digita("W 8800 3F"); espera("8800: 3F\015\012> ", 12);
      digita("w 8800"); espera("\012?\015\012> ", 6);

      $display("\n--- L (carrega sw/teste_monitor.asm em 8800h)");
      digita("L"); espera(">", 1);
      envia(`PROG_LEN & 8'hFF); envia(`PROG_LEN >> 8);
      for (j = 0; j < `PROG_LEN; j = j + 1) envia(prog[j]);
      envia(`PROG_SUM);
      espera("K\015\012> ", 5);

      $display("\n--- M (mostra o programa carregado)");
      digita("M 8800"); espera("38 0D\015\012> ", 9);

      $display("\n--- G (executa; o RET do programa volta ao monitor)");
      digita("G"); espera("OI GAR-8\015\012> ", 12);
      digita("g 8800"); espera("OI GAR-8\015\012> ", 12);

      $display("\n--- L com soma errada");
      digita("L"); espera(">", 1);
      envia(1); envia(0); envia(8'h42); envia(8'h00);
      espera("E\015\012> ", 5);

      $display("\n--- P (volta ao Pong) e tecla (volta ao monitor)");
      digita("P");
      repeat (20000) @(posedge clk);
      envia(" "); espera("ajuda)\015\012> ", 10);

      $display("\nOK: SO passou nos testes do monitor");
      $finish;
   end
endmodule
