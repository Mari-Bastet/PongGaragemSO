# Pong-Garagem

Computador de 8 bits com CPU própria (GAR-8) na Sipeed Tang Nano 20K.
ISA, mapas de memória e de E/S, e protocolo do bootloader: [docs/isa.md](docs/isa.md).

## Estrutura

| Pasta | Conteúdo |
|-------|----------|
| `rtl/` | CPU (`gar8_cpu.v`), SoC (`gar8_soc.v`), vídeo (`gar8_video.v`, `tmds_enc.v`, `hdmi_gowin.v`), som (`gar8_som.v`), topo da placa |
| `sw/`  | montador (`gasm.py`), bootloader (`boot.asm`), SO com monitor (`os.asm`), jogo (`pong.asm`, montado dentro do SO), carregador serial (`carregar.py`), teste de vídeo/som/botões (`teste_video.asm`) |
| `tb/`  | testbenches do Icarus: CPU, bootloader, SO (monitor), TMDS e vídeo/som/botões |
| `placa/` | pinos da Tang Nano 20K; `led_branco/` é o primeiro teste da placa |

## Uso

Requisitos: OSS CAD Suite em `C:\oss-cad-suite`, Python 3 com `pyserial`.

```
python build.py sim               # monta e roda os testes (~2 min; todos terminam com OK)
                                  # e grava build/quadro.png, a tela que o HDMI mostraria
python build.py so                # só monta o SO + Pong em build/so.bin (rápido)
python build.py placa             # gera build/pong_garagem.fs
python build.py gravar            # grava na SRAM (some ao desligar)
python build.py gravar --flash    # grava na flash
python sw/emulador.py sw/teste_video.asm   # roda no PC, sem placa: janela com a tela, W/S e setas = botões
python sw/emulador.py build/so.bin         # SO + Pong no PC; Enter no terminal abre o monitor
python sw/gasm.py prog.asm prog.bin
python sw/carregar.py COM4 prog.bin --reset   # grava, espera o boot e envia prog.bin
python sw/carregar.py COM4                    # só mostra a serial
python sw/carregar.py COM4 build/teste_video.bin --reset   # teste das fases 4, 5 e 6
python sw/carregar.py COM4 build/so.bin --reset            # troca o SO + Pong ao vivo
python sw/carregar.py COM4 prog.bin --monitor              # programa com ORG $8800, pelo comando L
python sw/tela_serial.py COM4                              # tela do Pong da placa pela USB (sem HDMI); W/S e setas = botões
```

A placa liga direto no Pong. Pelo PuTTY, qualquer tecla abre o monitor do SO
(comandos `?`, `M`, `W`, `L`, `G` e `P`; detalhes em [docs/isa.md](docs/isa.md)).

Sem monitor HDMI, o `sw/tela_serial.py` mostra no PC a tela que o Pong da placa manda pela serial
(o jogo continua rodando na GAR-8; o PC só desenha e repassa as teclas). Feche a janela (Esc)
antes de gravar. Roteiro da apresentação: [docs/Roteiro_Apresentacao.pdf](docs/Roteiro_Apresentacao.pdf).

Testes na placa e ligação dos botões na protoboard: [docs/roteiro_placa.md](docs/roteiro_placa.md).

A serial da placa é a segunda porta da Tang Nano (aqui, COM4), 9600 8N1.
**Abra a serial só depois de gravar**: a ponte USB trava a porta que estiver
aberta durante a gravação JTAG (se travar, desconecte e reconecte o cabo).
