# Pong-Garagem

Computador de 8 bits com CPU própria, a **GAR-8**, implementada em Verilog na FPGA
da placa Sipeed Tang Nano 20K. Sobre essa CPU rodam um bootloader, um sistema
operacional com monitor serial e um jogo de Pong para dois jogadores, com vídeo
HDMI, som e botões.

Projeto do Projeto Garagem da Pós-graduação em Computação Aplicada do IFSP,
campus Guarulhos.

**Equipe:** Welber Caetano Santos, Mariana Bastos Esteves e Lilian Letícia Firino Zilmar.

## Sumário

1. [Visão geral](#visão-geral)
2. [Arquitetura](#arquitetura)
3. [Funcionalidades](#funcionalidades)
4. [Estrutura do repositório](#estrutura-do-repositório)
5. [Requisitos](#requisitos)
6. [Como compilar e testar](#como-compilar-e-testar)
7. [Como gravar e usar na placa](#como-gravar-e-usar-na-placa)
8. [Monitor do sistema operacional](#monitor-do-sistema-operacional)
9. [Como escrever um programa para a GAR-8](#como-escrever-um-programa-para-a-gar-8)
10. [Ligação dos botões](#ligação-dos-botões)
11. [Validação](#validação)
12. [Problemas comuns](#problemas-comuns)
13. [Documentação](#documentação)

## Visão geral

```
            Tang Nano 20K (FPGA Gowin GW2AR-18, 27 MHz)
  ┌────────────────────────────────────────────────────────────┐
  │  CPU GAR-8 (3 MHz) ── ROM 2 KB ── RAM 16 KB                │
  │      │                                                     │
  │      ├── E/S 00h–03h: botões, serial 9600 bps, LEDs, tempo │
  │      └── E/S 80h–8Ah: vídeo (posições, placar, cor) e som  │
  │                                                            │
  │  Vídeo 640×480 @ 60 Hz → TMDS → HDMI                       │
  │  Som → I2S → amplificador da placa                         │
  └────────────────────────────────────────────────────────────┘
        │ USB (gravação JTAG + serial)
        ▼
       PC: montador, carregador serial, testes e visualização
```

Ao ligar a placa, a FPGA carrega o circuito da flash, a CPU executa o bootloader,
que copia o sistema operacional da ROM para a RAM, e o sistema operacional
inicia o Pong.

## Arquitetura

### CPU GAR-8

| Item | Descrição |
|------|-----------|
| Largura de dados | 8 bits |
| Endereços | 16 bits (até 64 KB) |
| Modelo | acumulador |
| Registradores | `A` (acumulador, 8 bits), `X` (índice, 16 bits), `SP` (pilha, 16 bits), `PC` (16 bits) |
| Flags | `Z` (resultado zero) e `C` (vai-um, empréstimo ou bit deslocado) |
| Instruções | carga e armazenamento, aritmética e lógica, deslocamentos, operações com `X`, desvios, `CALL`/`RET`, pilha e E/S por portas |
| Clock | 3 MHz (27 MHz da placa divididos por 9) |
| Formato | 1 byte de opcode + 0, 1 ou 2 bytes de operando, endereços em little-endian |

A tabela completa de instruções, com opcodes, tamanhos, efeitos e ciclos, está
em [docs/isa.md](docs/isa.md). Opcodes não definidos param a CPU.

### Mapa de memória

| Endereço | Uso |
|----------|-----|
| 0000h–00FFh | ROM: bootloader |
| 0100h–07FFh | ROM: imagem do sistema operacional + Pong |
| 8000h–87FFh | RAM: sistema operacional em execução e suas variáveis |
| 8800h–BFFFh | RAM: programas carregados pelo monitor e pilha (`SP` inicial = C000h) |

### Portas de E/S

| Porta | Entrada (`IN`) | Saída (`OUT`) |
|-------|----------------|---------------|
| 00h | botões (1 = apertado) | – |
| 01h | estado da serial: bit 0 = byte recebido, bit 1 = transmissor ocupado | – |
| 02h | byte recebido | envia um byte |
| 03h | contador de tempo (+1 a cada 10 ms) | LEDs da placa |
| 80h–85h | – | posição da bola, das raquetes e placares |
| 86h | – | cor dos objetos (RRRGGGBB) |
| 87h | bit 0 = início de um quadro novo | – |
| 88h, 8Ah | – | duração e nota do som |

### Vídeo

A saída é HDMI em 640×480 a 60 Hz. A tela é tratada como uma grade de 160×120
casas de 4×4 pixels. A CPU não desenha pixels: ela escreve as posições da bola,
das raquetes e os placares nas portas 80h–86h, e o circuito de vídeo
(`rtl/gar8_video.v`) gera a imagem durante a varredura. O sinal passa pelo
codificador TMDS (`rtl/tmds_enc.v`) e pelos serializadores da FPGA
(`rtl/hdmi_gowin.v`).

### Som

O gerador de tom (`rtl/gar8_som.v`) produz a nota escrita na porta 8Ah
(frequência = 23 437 / n Hz) pelo tempo definido na porta 88h e envia as amostras
por I2S ao amplificador da placa.

### Software

| Camada | Arquivo | Função |
|--------|---------|--------|
| Bootloader | `sw/boot.asm` | pisca os LEDs, copia o sistema operacional da ROM para a RAM e espera 2 s por um novo sistema pela serial; depois salta para 8000h |
| Sistema operacional | `sw/os.asm` | tabela de chamadas de sistema, monitor serial e início do jogo |
| Jogo | `sw/pong.asm` | Pong, montado junto com o sistema operacional |
| Montador | `sw/gasm.py` | traduz o Assembly da GAR-8 para binário |

## Funcionalidades

### Pong
- Dois jogadores, cada um com uma raquete.
- A bola rebate nas bordas superior e inferior e nas raquetes.
- Na primeira rebatida a bola acelera (1 e depois 2 casas por quadro); as raquetes andam 2 casas. A metade da
  raquete que recebe a bola define se ela sobe ou desce.
- Ponto para o adversário quando a bola passa da raquete, com som grave e pausa de 1 s.
- Vence quem fizer 10 pontos: a tela pisca verde e amarelo e toca uma escala subindo por 4 s; depois o placar é zerado.
- Liga no modo demonstração, e volta a ele após 10 s sem botões: as raquetes seguem a bola e a cor muda.
  Qualquer botão inicia uma partida nova, em 0 x 0.
- Os LEDs da placa mostram os botões pressionados.

### Sistema operacional
- Chamadas de sistema em endereços fixos (8003h–8012h): ler e escrever caractere,
  escrever texto, ler botões, tocar nota e esperar o próximo quadro.
- Monitor pela serial: mostrar e gravar memória, carregar e executar programas e
  voltar ao jogo.

### Ferramentas no PC
- `build.py`: monta o software, roda os testes, gera o bitstream e grava a placa.
- `sw/carregar.py`: envia programas pela serial, pelo bootloader ou pelo monitor.
- `sw/emulador.py`: emulador da GAR-8 em Python, para executar programas sem a placa.
- `sw/tela_serial.py`: visualização do jogo no PC quando não há monitor HDMI.
  O jogo continua sendo executado pela GAR-8; a placa envia a cada quadro as
  posições da bola, das raquetes e os placares, e o programa apenas os desenha
  e repassa o teclado como botões.

## Estrutura do repositório

| Pasta / arquivo | Conteúdo |
|-----------------|----------|
| `rtl/` | `gar8_cpu.v` (CPU), `gar8_soc.v` (memórias e E/S), `gar8_video.v`, `tmds_enc.v`, `hdmi_gowin.v` (vídeo), `gar8_som.v` (som), `top_tangnano20k.v` (topo da placa) |
| `sw/` | `gasm.py`, `boot.asm`, `os.asm`, `pong.asm`, `carregar.py`, `emulador.py`, `tela_serial.py` e programas de teste (`teste_cpu.asm`, `teste_carga.asm`, `teste_video.asm`, `teste_monitor.asm`) |
| `tb/` | testbenches do Icarus Verilog: CPU, bootloader, sistema operacional, TMDS e vídeo/som/botões |
| `placa/` | restrições de pinos da Tang Nano 20K (`tangnano20k.cst`) e o primeiro teste da placa (`led_branco/`) |
| `docs/` | ISA, tutorial de execução na placa (`roteiro_placa.md`), cronograma, guia do projeto e roteiro da apresentação |
| `build.py` | script de construção |

## Requisitos

### Hardware
- Sipeed Tang Nano 20K e cabo USB-C.
- Monitor ou TV com entrada HDMI (opcional; sem ele, use `sw/tela_serial.py`).
- 4 botões (fliperama ou microswitch) e jumpers com ponta fêmea.
- Alto-falante de 8 Ω no conector da placa (opcional).

### Software
- Windows 10 ou 11 (os comandos abaixo usam a COM da placa no Windows).
- [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) extraído em
  `C:\oss-cad-suite`. Fornece Yosys, nextpnr-himbaechel, gowin_pack,
  Icarus Verilog e openFPGALoader. O `build.py` adiciona as pastas `bin` e `lib`
  ao `PATH` automaticamente.
- Python 3 com `pyserial`:
  ```
  pip install pyserial
  ```
- Um terminal serial (PuTTY, ou o `miniterm` que acompanha o pyserial).

A placa aparece no Windows como duas portas; a serial é a segunda
("USB Serial Port", aqui COM4), em 9600 bps, 8N1. Nos comandos abaixo, troque
`COM4` pela porta da sua máquina.

## Como compilar e testar

Todos os comandos são executados dentro desta pasta.

| Comando | O que faz | Tempo |
|---------|-----------|-------|
| `python build.py sim` | monta todo o software e roda os testes de simulação; cada teste termina com `OK` | ~2 min |
| `python build.py so` | monta apenas o sistema operacional + Pong em `build/so.bin` | < 1 s |
| `python build.py placa` | sintetiza o circuito e gera `build/pong_garagem.fs` | alguns minutos |

O `sim` também grava `build/quadro.png`, a imagem que o circuito de vídeo
geraria no HDMI durante o teste.

Para executar um programa no emulador, sem a placa:
```
python sw/emulador.py build/so.bin          # sistema operacional + Pong; Enter no terminal abre o monitor
python sw/emulador.py sw/teste_video.asm    # teste de vídeo, som e botões
```

## Como gravar e usar na placa

### Gravar
```
python build.py placa              # gera o bitstream
python build.py gravar             # grava na SRAM (perde ao desligar)
python build.py gravar --flash     # grava na flash (permanece ao desligar)
```

Abra o terminal serial **somente depois** de gravar: a ponte USB da placa trava a
porta serial que estiver aberta durante a gravação JTAG.

### Uso normal
1. Ligue a placa no USB. O bootloader pisca os LEDs, envia `GAR-8 boot`, espera
   2 s e inicia o sistema operacional, que envia `SO GAR-8 v1` e inicia o Pong
   no modo demonstração; qualquer botão começa uma partida.
2. Com monitor HDMI ligado, o jogo aparece na tela. Sem monitor:
   ```
   python sw/tela_serial.py COM4
   ```
   Teclas: `W`/`S` para a raquete da esquerda, setas para a da direita, `Esc` fecha.
3. Os botões físicos e o teclado podem ser usados ao mesmo tempo.

### Trocar o software sem regravar o circuito
Depois de editar `sw/os.asm` ou `sw/pong.asm`:
```
python build.py so
python sw/carregar.py COM4 build/so.bin --reset
```
O `--reset` regrava a SRAM para reiniciar a CPU; o bootloader recebe o novo
sistema pela serial dentro dos 2 s de espera, confere a soma de verificação
(`K` = correta, `E` = erro) e o executa. Feche a `tela_serial.py` antes.
A troca vale até a placa reiniciar; para torná-la permanente, gere o bitstream
e grave na flash.

## Monitor do sistema operacional

Com o jogo rodando, qualquer tecla no terminal serial interrompe o Pong e abre o
monitor:
```
python -m serial.tools.miniterm COM4 9600
```

| Comando | Efeito |
|---------|--------|
| `?` | ajuda |
| `M end` | mostra 16 bytes a partir de `end` |
| `W end val` | grava o byte `val` em `end` |
| `L` | recebe um programa pela serial em 8800h (usado pelo `carregar.py --monitor`) |
| `G [end]` | executa a partir de `end` (padrão 8800h); o `RET` do programa volta ao monitor |
| `P` | volta ao Pong |

Números em hexadecimal.

Exemplo: gravar e executar um programa que soma 2 + 3 e escreve o resultado.

| Endereço | Bytes | Instrução |
|----------|-------|-----------|
| 8800 | `10 02` | `LDA #2` |
| 8802 | `20 03` | `ADD #3` |
| 8804 | `20 30` | `ADD #'0'` (converte o número em caractere) |
| 8806 | `46 06 80` | `CALL $8006` (escreve o caractere) |
| 8809 | `47` | `RET` |

```
> W 8800 10
> W 8801 02
  ...
> W 8809 47
> G
5
```

## Como escrever um programa para a GAR-8

Programas carregados pelo monitor começam em 8800h e terminam com `RET`:

```asm
        ORG $8800
        LDX #msg
        CALL $8009              ; escreve o texto apontado por X
        RET
msg:    DB "OI GAR-8",13,10,0
```

```
python sw/gasm.py prog.asm prog.bin
python sw/carregar.py COM4 prog.bin --monitor
```

Chamadas de sistema disponíveis (usar com `CALL`):

| Endereço | Função |
|----------|--------|
| 8003h | lê um caractere da serial para `A` |
| 8006h | escreve o caractere em `A` |
| 8009h | escreve o texto apontado por `X`, terminado em 0 |
| 800Ch | lê os botões para `A` |
| 800Fh | toca a nota em `A` (0 silencia) |
| 8012h | espera o próximo quadro da tela |

O montador aceita rótulos, `ORG`, `EQU`, `DB` (números, caracteres e textos),
`DW`, `DS`, números em decimal, hexadecimal (`$FF`, `0xFF`), binário (`%1010`)
e caractere (`'A'`), expressões com `+` e `-`, `<x` (byte baixo) e `>x` (byte alto),
e os modos de endereçamento da ISA (`#n`, `a`, `a,X`).

## Ligação dos botões

Cada botão liga um pino da placa ao GND. O pull-up é interno à FPGA, portanto
não há resistores. Em microswitches, use os terminais **COM** e **NO**.
Encaixe os jumpers direto nos pinos: na nossa protoboard os pinos da placa não
faziam contato.

| Botão | Pino |
|-------|------|
| Jogador 1 sobe | 73 |
| Jogador 1 desce | 74 |
| Jogador 2 sobe | 72 |
| Jogador 2 desce | 71 |
| Comum | GND |

Nunca ligue um botão ao 3V3 ou ao 5V. Detalhes e checklist de testes na placa:
[docs/roteiro_placa.md](docs/roteiro_placa.md).

## Validação

### Simulação (`python build.py sim`)

| Teste | O que verifica |
|-------|----------------|
| emulador | o emulador em Python executa o programa de teste da CPU |
| `tb_cpu` | todas as instruções da CPU |
| `tb_boot` | bootloader: início normal, carga pela serial, soma errada e tamanho excessivo |
| `tb_os` | sistema operacional: início no Pong, saída para o monitor e os comandos `?`, `M`, `W`, `L`, `G` e `P` |
| `tb_tmds` | codificação e decodificação TMDS e balanço DC |
| `tb_video` | quadro de vídeo, som e leitura dos botões |

### Na placa

Testados na Tang Nano 20K: gravação, CPU, bootloader, carga de programas pela
serial, monitor do sistema operacional e execução do Pong, acompanhada pelo
estado das variáveis do jogo e pela `tela_serial.py`. O checklist de vídeo HDMI,
som e botões está em [docs/roteiro_placa.md](docs/roteiro_placa.md).

## Problemas comuns

| Sintoma | Solução |
|---------|---------|
| `could not open port 'COM4'` | outro programa está usando a porta (terminal serial ou `tela_serial.py`); feche-o |
| a serial não mostra nada ou o `carregar.py` informa `não vi o bootloader` | a ponte USB travou; desconecte e reconecte o cabo |
| a porta COM4 não existe | consulte o Gerenciador de Dispositivos → Portas e use o número da "USB Serial Port" |
| erro ao executar `yosys` ou `iverilog` | confira se o OSS CAD Suite está em `C:\oss-cad-suite` |
| monitor HDMI sem sinal | teste outro monitor ou cabo; alguns aparelhos não aceitam 640×480 |
| `SO com N bytes, máximo 1792` | o sistema operacional + Pong ultrapassou o espaço da ROM |

## Documentação

- [docs/isa.md](docs/isa.md): conjunto de instruções, mapa de memória, portas de E/S, protocolo do bootloader e chamadas do sistema operacional.
- [docs/roteiro_placa.md](docs/roteiro_placa.md): gravação, ligação dos botões e checklist de testes na placa.
- [docs/Guia_Pong-Garagem.pdf](docs/Guia_Pong-Garagem.pdf): guia completo do projeto.
- [docs/Roteiro_Apresentacao.pdf](docs/Roteiro_Apresentacao.pdf): roteiro de demonstração.
- [docs/cronograma_responsabilidades.md](docs/cronograma_responsabilidades.md): cronograma e divisão de tarefas.
