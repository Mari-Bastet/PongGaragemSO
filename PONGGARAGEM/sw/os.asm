; =====================================================================
;  SO da GAR-8, versão 1
; =====================================================================
; Montado para 8000h. O bootloader copia este código da ROM (0100h) para
; a RAM (8000h) e pula para cá. Tamanho máximo: 1792 bytes (8000h-86FFh).
; O build.py cola o sw/pong.asm no fim deste arquivo antes de montar.
;
; Ao ligar: mostra "SO GAR-8 v1" na serial e começa o Pong.
; Qualquer tecla na serial sai do Pong e abre o monitor.
;
; Mapa da RAM do SO:
;   8000h-8014h  tabela de chamadas (os "ramais" fixos)
;   8015h-86FFh  código do SO e do Pong
;   8700h-87FFh  variáveis (o bootloader não copia nada aqui)
;   8800h-BFFFh  programa carregado pelo comando L e, no topo, a pilha
;
; Comandos do monitor (pelo PuTTY, 9600 bps):
;   ?            ajuda
;   M 8800       mostra 16 bytes a partir de 8800h
;   W 8800 3F    grava 3F em 8800h
;   L            recebe um programa em 8800h (usado pelo carregar.py --monitor)
;   G 8800       executa o programa (sem endereço: 8800h); RET volta ao monitor
;   P            volta para o Pong

; ---------- portas (docs/isa.md) ----------
BOTOES  EQU $00         ; IN: bits dos botões, 1 = apertado
SER_ST  EQU $01         ; IN: bit 0 = chegou byte, bit 1 = transmissor ocupado
SER_DAT EQU $02         ; IN: byte recebido / OUT: envia byte
LEDS    EQU $03         ; OUT: LEDs da placa
QUADRO  EQU $87         ; IN: bit 0 = quadro novo (ler limpa)
SOM     EQU $8A         ; OUT: nota (0 cala)

; ---------- constantes ----------
PROG    EQU $8800       ; onde o comando L guarda o programa
PROG_MAX EQU $3000      ; até 12 KB (sobram 2 KB para a pilha)
LINHA_MAX EQU 31        ; caracteres por linha (+ o 0 do fim)

; ---------- variáveis do SO (8700h-873Fh) ----------
LINHA   EQU $8700       ; 32 bytes: a linha digitada
NUM     EQU $8720       ; 2 bytes: último número lido por le_hex (baixo, alto)
END     EQU $8722       ; 2 bytes: endereço guardado pelo comando W
CONT    EQU $8724       ; contador de uso geral
DIG     EQU $8725       ; dígito em conversão
LEN     EQU $8726       ; 2 bytes: tamanho da carga (comando L)
SUM     EQU $8728       ; soma de verificação da carga
; 8740h-877Fh: variáveis do Pong (sw/pong.asm)

; =====================================================================
;  Tabela de chamadas: cada linha é um JMP de 3 bytes, então os
;  endereços andam de 3 em 3 e nunca mudam (como ramais de telefone).
; =====================================================================
        ORG $8000
        JMP inicio              ; 8000h  início do SO
        JMP le_char             ; 8003h  A = próximo caractere da serial
        JMP escreve_char        ; 8006h  envia o caractere que está em A
        JMP escreve_texto       ; 8009h  envia o texto apontado por X (até o 0)
        JMP le_botoes           ; 800Ch  A = bits dos botões
        JMP toca_som            ; 800Fh  toca a nota em A (0 cala)
        JMP espera_quadro       ; 8012h  espera o próximo quadro da tela

; =====================================================================
;  Início: anuncia e começa o jogo
; =====================================================================
inicio: LDSP #$C000             ; pilha no topo da RAM
        LDX #msg_ola
        CALL escreve_texto
        JMP pong                ; sw/pong.asm

; =====================================================================
;  Chamadas de sistema
; =====================================================================

; le_char: espera chegar um byte pela serial e devolve em A.
le_char:
        IN SER_ST               ; lê o estado da serial
        AND #1                  ; fica só com o bit 0 ("chegou byte")
        JZ le_char              ; deu zero: nada chegou, pergunta de novo
        IN SER_DAT              ; chegou: pega o byte
        RET

; escreve_char: envia pela serial o byte que está em A (A não muda).
escreve_char:
        PUSH                    ; guarda A na pilha (o teste abaixo estraga A)
ec_espera:
        IN SER_ST
        AND #2                  ; bit 1 = transmissor ocupado
        JNZ ec_espera           ; ocupado: espera
        POP                     ; devolve o caractere para A
        OUT SER_DAT             ; envia
        RET

; escreve_texto: envia os bytes a partir do endereço em X até achar um 0.
escreve_texto:
        LDA 0,X                 ; A = byte no endereço X
        JZ et_fim               ; 0 marca o fim do texto
        CALL escreve_char
        INX                     ; próximo byte
        JMP escreve_texto
et_fim: RET

; le_botoes: A = botões (bit 0 = S2, 1 = J1 sobe, 2 = J1 desce, 3 = J2 sobe, 4 = J2 desce).
le_botoes:
        IN BOTOES
        RET

; toca_som: toca a nota em A (frequência = 23437 / A Hz; 0 cala).
toca_som:
        OUT SOM
        RET

; espera_quadro: volta só quando começa um quadro novo (60 vezes por segundo).
espera_quadro:
        IN QUADRO               ; bit 0 liga no começo de cada quadro
        AND #1
        JZ espera_quadro        ; ainda não: pergunta de novo
        RET

; =====================================================================
;  Monitor: o "balcão de atendimento" pela serial
; =====================================================================
monitor:
        LDX #msg_monitor
        CALL escreve_texto
mon_laco:
        LDSP #$C000             ; cada comando começa com a pilha limpa
        LDX #msg_prompt         ; "> "
        CALL escreve_texto
        CALL le_linha           ; espera a pessoa digitar e apertar Enter
        LDX #LINHA              ; X aponta para o começo da linha
        CALL pula_espacos
        LDA 0,X                 ; A = primeira letra
        JZ mon_laco             ; linha vazia: pede de novo
        INX                     ; X passa para depois da letra
        CMP #'a'                ; minúscula? (A >= 'a')
        JC mon_maiusc
        SUB #32                 ; 'm' - 32 = 'M'
mon_maiusc:
        CMP #'?'                ; cada CMP + JZ é um "se for esta letra, vá para..."
        JZ cmd_ajuda
        CMP #'M'
        JZ cmd_mostra
        CMP #'W'
        JZ cmd_grava
        CMP #'G'
        JZ cmd_executa
        CMP #'L'
        JZ cmd_carrega
        CMP #'P'
        JZ pong
mon_erro:
        LDX #msg_erro           ; comando desconhecido ou número faltando
        CALL escreve_texto
        JMP mon_laco

; ---------- ? : ajuda ----------
cmd_ajuda:
        LDX #msg_ajuda
        CALL escreve_texto
        JMP mon_laco

; ---------- M end : mostra 16 bytes ----------
cmd_mostra:
        CALL le_hex             ; NUM = endereço digitado
        JC mon_erro             ; C = 1: não havia número
        CALL num_para_x         ; X = NUM
        CALL escreve_hex4       ; "8800"
        LDA #':'
        CALL escreve_char
        LDA #16                 ; 16 bytes
        STA CONT
cm_laco:
        LDA #' '
        CALL escreve_char
        LDA 0,X                 ; A = conteúdo da gaveta X
        CALL escreve_hex2       ; "3F"
        INX
        LDA CONT                ; CONT = CONT - 1
        SUB #1
        STA CONT
        JNZ cm_laco             ; ainda não chegou a zero: repete
        CALL nova_linha
        JMP mon_laco

; ---------- W end valor : grava um byte ----------
cmd_grava:
        CALL le_hex             ; primeiro número: o endereço
        JC mon_erro
        LDA NUM                 ; guarda o endereço em END
        STA END
        LDA NUM+1
        STA END+1
        CALL le_hex             ; segundo número: o valor
        JC mon_erro
        LDA END+1               ; X = endereço
        TAXH
        LDA END
        TAXL
        LDA NUM                 ; A = valor (byte baixo)
        STA 0,X                 ; grava!
        CALL escreve_hex4       ; confirma lendo de volta: "8800: 3F"
        LDA #':'
        CALL escreve_char
        LDA #' '
        CALL escreve_char
        LDA 0,X
        CALL escreve_hex2
        CALL nova_linha
        JMP mon_laco

; ---------- G end : executa ----------
cmd_executa:
        CALL le_hex
        JNC ce_tem              ; tem endereço
        LDA #<PROG              ; sem endereço: usa 8800h
        STA NUM
        LDA #>PROG
        STA NUM+1
ce_tem: LDX #mon_laco           ; empilha o endereço de volta, como um CALL faria:
        PHX                     ; assim o RET do programa volta para o monitor
        CALL num_para_x
        JPX                     ; PC = X: pula para o programa

; ---------- L : recebe um programa em 8800h ----------
; Protocolo igual ao do bootloader: responde '>', recebe tamanho (2 bytes,
; baixo primeiro), os bytes e a soma; responde 'K' (certo) ou 'E' (erro).
cmd_carrega:
        LDA #'>'
        CALL escreve_char
        CALL le_char            ; tamanho, byte baixo
        STA LEN
        TAXL
        CALL le_char            ; tamanho, byte alto
        STA LEN+1
        TAXH
        CPX #PROG_MAX+1         ; grande demais?
        JNC cc_erro
        LDA #0
        STA SUM
        LDX #0                  ; X conta os bytes recebidos
cc_laco:
        TXLA                    ; X == LEN ? (compara byte a byte)
        CMP LEN
        JNZ cc_mais
        TXHA
        CMP LEN+1
        JZ cc_fim
cc_mais:
        CALL le_char
        STA PROG,X              ; guarda em 8800h + X
        ADD SUM                 ; soma de verificação
        STA SUM
        INX
        JMP cc_laco
cc_fim: CALL le_char            ; soma enviada pelo PC
        CMP SUM
        JNZ cc_erro
        LDA #'K'
        JMP cc_resp
cc_erro:
        LDA #'E'
cc_resp:
        CALL escreve_char
        CALL nova_linha
        JMP mon_laco

; =====================================================================
;  Funções de apoio do monitor
; =====================================================================

; le_linha: guarda o que se digita em LINHA até o Enter, terminando com 0.
; Mostra de volta cada letra (eco) e aceita Backspace.
le_linha:
        LDX #LINHA
ll_laco:
        CALL le_char
        CMP #13                 ; Enter
        JZ ll_fim
        CMP #10                 ; o PuTTY pode mandar 10 junto: ignora
        JZ ll_laco
        CMP #8                  ; Backspace (8 ou 127)
        JZ ll_apaga
        CMP #127
        JZ ll_apaga
        CPX #LINHA+LINHA_MAX    ; linha cheia: ignora o resto
        JZ ll_laco
        STA 0,X                 ; guarda a letra
        INX
        CALL escreve_char       ; eco: mostra a letra no terminal
        JMP ll_laco
ll_apaga:
        CPX #LINHA              ; nada para apagar?
        JZ ll_laco
        DEX
        LDA #8                  ; volta, escreve espaço, volta
        CALL escreve_char
        LDA #' '
        CALL escreve_char
        LDA #8
        CALL escreve_char
        JMP ll_laco
ll_fim: LDA #0                  ; marca o fim da linha
        STA 0,X
        JMP nova_linha          ; (o RET de nova_linha volta a quem chamou)

; pula_espacos: avança X enquanto houver espaço.
pula_espacos:
        LDA 0,X
        CMP #' '
        JNZ pe_fim
        INX
        JMP pula_espacos
pe_fim: RET

; hex_digito: converte o caractere em A no seu valor ('7' -> 7, 'B' ou 'b' -> 11).
; Sai com C = 0 e A = valor, ou C = 1 se não for dígito hexadecimal.
hex_digito:
        CMP #'0'
        JC hd_nao               ; antes do '0'
        CMP #'9'+1
        JNC hd_letra            ; depois do '9'
        SUB #'0'                ; '0'..'9' -> 0..9 (C fica 0)
        RET
hd_letra:
        CMP #'a'
        JC hd_maiusc
        SUB #32                 ; minúscula -> maiúscula
hd_maiusc:
        CMP #'A'
        JC hd_nao
        CMP #'F'+1
        JNC hd_nao
        SUB #'A'-10             ; 'A'..'F' -> 10..15 (C fica 0)
        RET
hd_nao: LDA #0                  ; liga o C: 0 - 1 "pede emprestado"
        CMP #1
        RET

; le_hex: lê um número hexadecimal (até 4 dígitos) a partir de X.
; Sai com NUM = número, X depois dele, C = 0; ou C = 1 se não havia dígito.
; Cada dígito novo empurra o número 4 bits para a esquerda:
; "3F" = 3, depois 3 x 16 + 15 = 63.
le_hex:
        CALL pula_espacos
        LDA #0
        STA NUM
        STA NUM+1
        STA CONT                ; quantos dígitos foram lidos
lh_laco:
        LDA 0,X
        CALL hex_digito
        JC lh_fim               ; não é dígito: acabou o número
        STA DIG
        ; NUM = NUM x 16 + DIG (16 bits = 2 gavetas: NUM baixo, NUM+1 alto)
        LDA NUM+1               ; alto = alto << 4 ...
        SHL
        SHL
        SHL
        SHL
        STA NUM+1
        LDA NUM                 ; ... + os 4 bits de cima do baixo
        SHR
        SHR
        SHR
        SHR
        OR NUM+1
        STA NUM+1
        LDA NUM                 ; baixo = (baixo << 4) + dígito
        SHL
        SHL
        SHL
        SHL
        OR DIG
        STA NUM
        INX
        LDA CONT
        ADD #1
        STA CONT
        JMP lh_laco
lh_fim: LDA CONT                ; nenhum dígito? 0 - 1 liga o C (erro)
        CMP #1
        RET

; num_para_x: X = NUM.
num_para_x:
        LDA NUM+1
        TAXH
        LDA NUM
        TAXL
        RET

; escreve_hex2: escreve A como 2 dígitos hexadecimais (63 -> "3F").
escreve_hex2:
        PUSH                    ; guarda o número
        SHR                     ; os 4 bits de cima viram o primeiro dígito
        SHR
        SHR
        SHR
        CALL escreve_digito
        POP
        AND #$0F                ; os 4 bits de baixo, o segundo dígito
escreve_digito:                 ; A = 0..15 -> escreve '0'..'9' ou 'A'..'F'
        CMP #10
        JC ed_num
        ADD #'A'-'0'-10         ; pula os símbolos entre '9' e 'A'
ed_num: ADD #'0'
        JMP escreve_char

; escreve_hex4: escreve X como 4 dígitos ("8800"). X não muda.
escreve_hex4:
        TXHA
        CALL escreve_hex2
        TXLA
        JMP escreve_hex2

; nova_linha: pula para a linha de baixo no terminal.
nova_linha:
        LDA #13
        CALL escreve_char
        LDA #10
        JMP escreve_char

; ---------- textos ----------
msg_ola:     DB "SO GAR-8 v1",13,10,0
msg_monitor: DB 13,10,"Monitor GAR-8 (? = ajuda)",13,10,0
msg_prompt:  DB "> ",0
msg_erro:    DB "?",13,10,0
msg_ajuda:   DB "M end      mostra 16 bytes",13,10
             DB "W end val  grava um byte",13,10
             DB "L          carrega programa em 8800",13,10
             DB "G [end]    executa (8800)",13,10
             DB "P          Pong",13,10,0

; =====================================================================
;  Daqui para baixo: o Pong (sw/pong.asm), colado pelo build.py.
; =====================================================================
