; =====================================================================
;  Pong-Garagem (fase 7)
; =====================================================================
; O build.py cola este arquivo no fim do sw/os.asm, para o Pong ficar
; dentro da ROM e começar sozinho quando a placa liga. Por isso não tem
; ORG e usa as portas e funções definidas no os.asm.
;
; Regras:
; - cada raquete rebate a bola; na primeira rebatida a bola fica mais
;   rápida (1 e depois 2 casas por quadro); as raquetes andam 2 casas; bater na metade de cima da raquete
;   manda a bola para cima, na de baixo, para baixo
; - bola que passa da raquete: ponto para o outro, som grave, pausa de 1 s
; - quem chega a PONTOS ganha: a tela pisca verde e amarelo e toca uma
;   escala subindo por 4 s; depois o placar zera
; - liga no modo demonstração (as raquetes seguem a bola e a cor muda), e
;   volta a ele depois de 10 s sem ninguém apertar botão; qualquer botão
;   começa uma partida nova em 0 x 0
; - uma tecla na serial sai do jogo e abre o monitor

; ---------- portas de vídeo (docs/isa.md) ----------
BOLA_X  EQU $80
BOLA_Y  EQU $81
RAQ1    EQU $82
RAQ2    EQU $83
PLACAR1 EQU $84
PLACAR2 EQU $85
COR     EQU $86         ; cor RRRGGGBB

; ---------- constantes do jogo ----------
RAQ_MAX EQU 104         ; 120 linhas - 16 da raquete
AGUDO   EQU 53          ; bip de rebatida (cerca de 440 Hz)
GRAVE   EQU 106         ; som de ponto (cerca de 220 Hz)
PONTOS  EQU 10          ; pontos para ganhar a partida
VEL_MAX EQU 2           ; casas por quadro, no máximo
OCIO_DEMO EQU 600       ; quadros sem botão até o demo (10 s)
PAUSA_PONTO EQU 60      ; quadros parados depois de um ponto (1 s)
PAUSA_FIM EQU 240       ; quadros parados no fim da partida (4 s)
COR_JOGO EQU $FF        ; branco
COR_DEMO EQU $1F        ; ciano (000 111 11)
COR_VIT1 EQU $1C        ; verde (000 111 00): vitória, piscando com
COR_VIT2 EQU $FC        ; amarelo (111 111 00)

; ---------- variáveis do Pong (8740h-877Fh) ----------
BX      EQU $8740       ; bola: coluna (0-158)
BY      EQU $8741       ; bola: linha (0-118)
VX      EQU $8742       ; velocidade X: +1..+3 ou -1..-3 ($FF = -1)
VY      EQU $8743       ; velocidade Y: +1 ou -1
R1      EQU $8744       ; topo da raquete 1
R2      EQU $8745       ; topo da raquete 2
P1      EQU $8746       ; placar 1
P2      EQU $8747       ; placar 2
BT      EQU $8748       ; botões deste quadro (de verdade ou da "IA")
OCIO    EQU $8749       ; 2 bytes: quadros sem ninguém apertar
DEMO    EQU $874B       ; 1 = modo demonstração
VEL     EQU $874C       ; rapidez atual da bola (1..VEL_MAX)
SAQUE   EQU $874D       ; direção da próxima bola: 1 ou $FF
PAUSA   EQU $874E       ; quadros que faltam de pausa
FIM     EQU $874F       ; 1 = partida acabou, esperando a pausa
RAQ     EQU $8750       ; topo da raquete que está sendo testada
TMP     EQU $8751       ; rascunho
TECLAS  EQU $8752       ; botões vindos da serial (sw/tela_serial.py)
ESPELHO EQU $8753       ; 1 = a tela_serial.py está ligada: manda o quadro pela serial

; =====================================================================
;  Laço principal: uma volta por quadro (60 por segundo)
; =====================================================================
pong:
        LDSP #$C000
        LDA #0
        STA TECLAS
        STA ESPELHO
        CALL pong_reinicia
        LDA #1                  ; liga no demo: a bola não marca pontos para
        STA DEMO                ; ninguém, e o 1º botão começa a partida em 0 x 0
pong_laco:
pz_espera:                      ; 1. espera o quadro novo...
        IN SER_ST               ; ...e olha a serial: byte de 80h para cima
        AND #1                  ; são botões vindos do PC; outro byte (uma
        JZ pz_quadro            ; tecla no PuTTY) sai para o monitor
        IN SER_DAT
        CMP #$80
        JC pong_sai
        CMP #$FF                ; FF: a tela fechou (ou vai gravar): para o
        JZ pz_semtela           ; espelho, senão a ponte USB trava na gravação
        AND #%11110
        STA TECLAS
        LDA #1
        STA ESPELHO
        JMP pz_quadro
pz_semtela:
        LDA #0
        STA TECLAS
        STA ESPELHO
pz_quadro:
        IN QUADRO
        AND #1
        JZ pz_espera
        CALL le_controles       ; 2. botões (ou a "IA" no demo)
        CALL move_raquetes
        CALL conta_pausa        ; 3. depois de um ponto, a bola espera
        LDA PAUSA
        JNZ pz_desenha
        CALL move_bola          ; 4. a bola anda e bate
        CALL bate_paredes
        CALL bate_raquetes
        CALL confere_ponto
pz_desenha:
        CALL desenha            ; 5. manda tudo para o vídeo
        JMP pong_laco

pong_sai:
        LDA #0
        OUT SOM
        OUT LEDS
        JMP monitor             ; sw/os.asm

; =====================================================================
;  Começo de partida e de jogada
; =====================================================================

; pong_reinicia: placar zerado, raquetes no meio, bola no centro.
pong_reinicia:
        LDA #0
        STA P1
        STA P2
        STA DEMO
        STA OCIO
        STA OCIO+1
        STA FIM
        LDA #52                 ; (120 - 16) / 2
        STA R1
        STA R2
        LDA #1
        STA SAQUE
        STA VY
        ; continua em centraliza_bola

; centraliza_bola: bola no meio, devagar, indo para o lado de SAQUE.
centraliza_bola:
        LDA #79
        STA BX
        LDA #59
        STA BY
        LDA #1
        STA VEL
        LDA SAQUE
        STA VX
        LDA #PAUSA_PONTO
        STA PAUSA
        RET

; conta_pausa: desconta 1 da pausa. No fim da partida toca a escala da
; vitória e, quando a pausa acaba, zera o placar.
conta_pausa:
        LDA PAUSA
        JZ cpa_fim              ; não está em pausa
        SUB #1
        STA PAUSA
        JZ cpa_acabou
        LDA FIM                 ; pausa de vitória: uma nota a cada 16 quadros;
        JZ cpa_fim              ; a nota é a própria PAUSA (224, 208... 16), e
        LDA PAUSA               ; nota menor é som mais agudo: a escala sobe
        AND #15
        JNZ cpa_fim
        LDA PAUSA
        OUT SOM
        RET
cpa_acabou:
        LDA FIM                 ; a pausa acabou: era o fim da partida?
        JZ cpa_fim
        LDA #0
        STA FIM
        STA P1
        STA P2
cpa_fim:
        RET

; =====================================================================
;  Controles e modo demonstração
; =====================================================================

; le_controles: BT = botões dos jogadores. Conta o tempo sem ninguém
; jogar e, depois de 10 s, liga o modo demonstração.
le_controles:
        IN BOTOES
        OR TECLAS               ; botões da placa ou do teclado do PC
        AND #%11110             ; só os 4 botões dos jogadores
        STA BT
        JZ lc_ninguem
        LDA #0                  ; alguém jogou: zera o tempo ocioso
        STA OCIO
        STA OCIO+1
        LDA DEMO
        JZ lc_fim
        JMP pong_reinicia       ; estava no demo: partida nova
lc_ninguem:
        LDA DEMO
        JNZ ia                  ; no demo, o jogo controla as raquetes
        LDA OCIO+1              ; OCIO = OCIO + 1, usando o X (16 bits),
        TAXH                    ; porque 600 não cabe em 1 byte
        LDA OCIO
        TAXL
        INX
        TXLA
        STA OCIO
        TXHA
        STA OCIO+1
        CPX #OCIO_DEMO          ; chegou a 600?
        JC lc_fim
        LDA #1                  ; liga o demo e zera o placar
        STA DEMO
        LDA #0
        STA P1
        STA P2
        JMP ia
lc_fim: RET

; ia: "aperta os botões" para cada raquete seguir a bola. Compara
; números pares (topo + 6 e a linha da bola sem o bit 0), porque a
; raquete anda de 2 em 2 e, com um ímpar, ficaria tremendo.
ia:     LDA BY
        AND #$FE
        STA TMP
        LDA R1                  ; meio da raquete 1 = topo + 6
        ADD #6
        CMP TMP
        JZ ia_r2                ; já está na altura da bola
        JNC ia_1sobe            ; meio abaixo da bola: sobe
        LDA BT                  ; meio acima da bola: desce
        OR #%00100
        STA BT
        JMP ia_r2
ia_1sobe:
        LDA BT
        OR #%00010
        STA BT
ia_r2:  LDA R2                  ; o mesmo para a raquete 2
        ADD #6
        CMP TMP
        JZ ia_fim
        JNC ia_2sobe
        LDA BT
        OR #%10000
        STA BT
        JMP ia_fim
ia_2sobe:
        LDA BT
        OR #%01000
        STA BT
ia_fim: RET

; move_raquetes: cada botão sobe ou desce 2 casas, sem sair da tela.
; O topo fica sempre par (começa em 52; RAQ_MAX = 104), então o teste
; de 0 e de RAQ_MAX continua exato.
move_raquetes:
        LDA BT                  ; jogador 1 sobe
        AND #%00010
        JZ mr_1desce
        LDA R1
        JZ mr_1desce            ; já está no topo
        SUB #2
        STA R1
mr_1desce:
        LDA BT
        AND #%00100
        JZ mr_2sobe
        LDA R1
        CMP #RAQ_MAX            ; já está embaixo?
        JNC mr_2sobe
        ADD #2
        STA R1
mr_2sobe:
        LDA BT                  ; jogador 2
        AND #%01000
        JZ mr_2desce
        LDA R2
        JZ mr_2desce
        SUB #2
        STA R2
mr_2desce:
        LDA BT
        AND #%10000
        JZ mr_fim
        LDA R2
        CMP #RAQ_MAX
        JNC mr_fim
        ADD #2
        STA R2
mr_fim: RET

; =====================================================================
;  Bola
; =====================================================================

; move_bola: X = X + VX; Y = Y + VY. (Somar $FF é o mesmo que tirar 1.)
move_bola:
        LDA BX
        ADD VX
        STA BX
        LDA BY
        ADD VY
        STA BY
        RET

; bate_paredes: no topo a bola passa a descer; no fundo, a subir.
bate_paredes:
        LDA BY
        JZ bp_desce
        CMP #118                ; 120 linhas - 2 da bola
        JC bp_fim
        LDA #118
        STA BY
        LDA #$FF                ; -1: sobe
        STA VY
        RET
bp_desce:
        LDA #1
        STA VY
bp_fim: RET

; bate_raquetes: a bola chegou na coluna de uma raquete, na altura dela?
; A bola anda até 3 casas por quadro, então testamos uma faixa de
; 3 colunas, e não uma coluna exata (senão ela poderia "pular" a raquete).
bate_raquetes:
        LDA VX
        AND #$80                ; bit 7 ligado = número negativo = indo à esquerda
        JZ br_direita
        LDA BX                  ; raquete 1, colunas 4-5: bola em 3, 4 ou 5
        CMP #3
        JC br_fim
        CMP #6
        JNC br_fim
        LDA R1
        STA RAQ
        CALL na_altura
        JC br_fim               ; C = 1: passou por cima ou por baixo
        LDA #6                  ; encosta a bola na raquete
        STA BX
        JMP rebate
br_direita:
        LDA BX                  ; raquete 2, colunas 154-155: bola em 153, 154 ou 155
        CMP #153
        JC br_fim
        CMP #156
        JNC br_fim
        LDA R2
        STA RAQ
        CALL na_altura
        JC br_fim
        LDA #152
        STA BX
        JMP rebate
br_fim: RET

; na_altura: C = 0 se a bola (linhas BY e BY+1) encosta na raquete
; (linhas RAQ até RAQ+15); C = 1 se não encosta.
na_altura:
        LDA BY
        ADD #1
        CMP RAQ                 ; pé da bola acima do topo da raquete?
        JC na_nao
        LDA RAQ
        ADD #16
        STA TMP
        LDA BY
        CMP TMP                 ; topo da bola abaixo do pé da raquete?
        JNC na_nao
        LDA #0                  ; acertou: C = 0 (0 não é menor que 0)
        CMP #0
        RET
na_nao: LDA #0                  ; errou: C = 1 (0 é menor que 1)
        CMP #1
        RET

; rebate: inverte a direção X, acelera e toca o bip.
rebate:
        LDA VEL                 ; VEL = VEL + 1, até VEL_MAX
        CMP #VEL_MAX
        JNC rb_dir
        ADD #1
        STA VEL
rb_dir: LDA VX
        AND #$80
        JZ rb_esq               ; ia para a direita: agora vai para a esquerda
        LDA VEL                 ; ia para a esquerda: agora vai para a direita
        STA VX
        JMP rb_vy
rb_esq: LDA VEL                 ; número negativo: inverte os bits e soma 1
        XOR #$FF                ; (3 vira $FD, que é -3)
        ADD #1
        STA VX
rb_vy:  LDA RAQ                 ; metade de baixo da raquete: desce;
        ADD #7                  ; metade de cima: sobe
        CMP BY
        JC rb_desce
        LDA #$FF
        STA VY
        JMP rb_som
rb_desce:
        LDA #1
        STA VY
rb_som: LDA #AGUDO
        OUT SOM
        RET

; confere_ponto: a bola passou de uma raquete?
confere_ponto:
        LDA BX
        CMP #2
        JC ponto_j2             ; saiu pela esquerda
        CMP #157
        JC cf_fim               ; ainda na quadra
        LDA VX                  ; 157 ou mais: saiu pela direita, ou passou
        AND #$80                ; do 0 indo para a esquerda (0 - 1 = 255)
        JNZ ponto_j2
ponto_j1:                       ; saiu pela direita: ponto do jogador 1
        LDA P1
        ADD #1
        STA P1
        LDA #1                  ; a próxima bola vai para quem perdeu
        STA SAQUE
        JMP ponto
ponto_j2:                       ; saiu pela esquerda: ponto do jogador 2
        LDA P2
        ADD #1
        STA P2
        LDA #$FF
        STA SAQUE
ponto:  LDA #GRAVE
        OUT SOM
        CALL centraliza_bola
        LDA P1                  ; alguém ganhou?
        CMP #PONTOS
        JZ fim_partida
        LDA P2
        CMP #PONTOS
        JNZ cf_fim
fim_partida:
        LDA #1
        STA FIM
        LDA #PAUSA_FIM
        STA PAUSA
cf_fim: RET

; =====================================================================
;  Desenho: a CPU só escreve as posições; o circuito de vídeo desenha
; =====================================================================
desenha:
        ; espelho na serial (sw/tela_serial.py): FF BX BY R1 R2 P1 P2 BT+DEMO,
        ; só depois que ela mandar o primeiro botão (o PuTTY fica limpo).
        ; Nenhum valor chega a FF, então FF marca o começo de cada quadro.
        LDA #$FF
        CALL espelha
        LDA BX
        OUT BOLA_X
        CALL espelha       ; espelha não muda o A
        LDA BY
        OUT BOLA_Y
        CALL espelha
        LDA R1
        OUT RAQ1
        CALL espelha
        LDA R2
        OUT RAQ2
        CALL espelha
        LDA P1
        OUT PLACAR1
        CALL espelha
        LDA P2
        OUT PLACAR2
        CALL espelha
        LDA BT                  ; botões nos bits 1-4, demo no bit 0
        OR DEMO
        CALL espelha
        LDA FIM                 ; vitória: pisca verde/amarelo a cada 16 quadros
        JZ ds_demo
        LDA PAUSA
        AND #16
        JZ ds_vit1
        LDA #COR_VIT2
        JMP ds_cor
ds_vit1:
        LDA #COR_VIT1
        JMP ds_cor
ds_demo:
        LDA DEMO                ; cor: branco no jogo, ciano no demo
        JZ ds_jogo
        LDA #COR_DEMO
        JMP ds_cor
ds_jogo:
        LDA #COR_JOGO
ds_cor: OUT COR
        LDA BT                  ; LEDs mostram os botões
        OUT LEDS
        RET

; espelha: manda A pela serial se a tela_serial.py estiver ligada (A não muda).
espelha:
        PUSH
        LDA ESPELHO
        JZ es_nao
        POP
        JMP escreve_char
es_nao: POP
        RET
