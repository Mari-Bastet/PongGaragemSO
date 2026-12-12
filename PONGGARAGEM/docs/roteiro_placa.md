# Como executar o Pong-Garagem na placa

Passo a passo para ligar a Tang Nano 20K, ligar os botões e jogar.
Todos os comandos rodam dentro da pasta `PONGGARAGEM`. Nos exemplos a placa
está na **COM4**; troque pelo número da sua máquina.

## 1. Preparar o computador (uma vez)

1. Clonar o repositório:
   `git clone https://github.com/Mari-Bastet/PongGaragemSO.git`
2. Baixar o **OSS CAD Suite** para Windows
   (github.com/YosysHQ/oss-cad-suite-build/releases, arquivo `windows-x64`) e
   extrair em `C:\oss-cad-suite`.
3. Instalar o Python 3 e depois `pip install pyserial`.
4. Driver da placa: se o Windows não achar o gravador na primeira gravação, use
   o **Zadig** para trocar o driver da "Interface 0" da placa para **WinUSB**
   (só a interface 0; a 1 é a serial e fica como está).
5. Achar a porta serial no Gerenciador de Dispositivos: é a "USB Serial Port".

Conferir: `python build.py sim` mostra 6 linhas começando com `OK:`.

## 2. Ligar os botões

**Sem protoboard.** Na nossa protoboard os pinos da Tang Nano não fazem
contato; os botões só funcionaram com os jumpers encaixados direto nos pinos.
Use jumpers com ponta **fêmea** no lado da placa.

Não precisa de resistor: o pull-up está dentro da FPGA. Cada botão liga um pino
ao **GND**; apertado, o pino vai a 0.

Posição dos pinos com a placa de **USB-C para cima** e o chip virado para você
(os números também estão impressos embaixo da placa):

| Botão | Pino | Onde fica |
|-------|------|-----------|
| Jogador 1 sobe  | 73  | lado esquerdo, 1º pino a partir do USB-C |
| Jogador 1 desce | 74  | lado esquerdo, 2º pino |
| Jogador 2 sobe  | 72  | lado direito, 17º pino (logo depois do 3V3) |
| Jogador 2 desce | 71  | lado direito, 18º pino |
| Comum           | GND | lado direito, 2º ou 15º pino (todos os GND são o mesmo ponto) |

Lado direito, a partir do USB-C: 5V, **GND**, 12 pinos de sinal, **GND**, 3V3,
**72**, **71**, 53, 52.

Em cada microswitch:
- terminal **NO** → pino do botão;
- terminal **COM** → GND. Ligue os COM dos dois botões de cada jogador entre
  si e leve um só fio até um GND;
- terminal **NC** fica livre (se o botão parecer sempre apertado, o fio está
  no NC).

Prenda bem os fios nos terminais (solda, se der): fita solta é o que mais falha.

⚠️ **Nunca ligue um botão no 3V3 ou no 5V**, que ficam ao lado do GND e do 72:
apertar o botão ligaria a alimentação direto no GND.

Opcionais: monitor/TV no **HDMI** da placa e alto-falante de 8 Ω no conector
branco da placa (marcado SPK embaixo), que já tem amplificador.

## 3. Gravar na placa

### Para a apresentação: gravar na flash (fica ao desligar)
```
python build.py placa              # gera o circuito com o Pong dentro (alguns minutos)
python build.py gravar --flash
```
Depois disso, é só ligar a placa no USB que o Pong começa sozinho.

### Para testar uma mudança no `sw/pong.asm` (some ao desligar)
```
python build.py so
python sw/carregar.py COM4 build/so.bin --reset
```
Precisa de `build/pong_garagem.fs` (gerado pelo `build.py placa`). Ao tirar o
USB, a placa volta ao que está na flash.

### Regra de ouro da gravação

**Nada pode estar usando a serial durante a gravação.** Feche a
`tela_serial.py` com **Esc** (fechar a janela de outro jeito deixa a placa
mandando dados) e feche o PuTTY. Se a gravação travar, cancele, tire e ponha
o cabo USB de volta e grave de novo.

## 4. Jogar

1. Ligue a placa no USB. Ela pisca os LEDs, espera 2 s e começa no **modo
   demonstração**: tela ciano, raquetes jogando sozinhas.
2. **Qualquer botão** começa uma partida em **0 x 0**, em branco.
3. Cada botão move a raquete 2 casas; a bola acelera na primeira rebatida.
4. Ponto: som grave e a bola volta ao meio depois de 1 s, indo para quem perdeu.
5. Quem fizer **10 pontos** ganha: a tela pisca verde e amarelo e toca uma
   escala subindo por 4 s; depois o placar zera.
6. 10 s sem ninguém apertar nada: volta ao modo demonstração.

Os LEDs da placa mostram os botões apertados: J1 sobe = LED 1, J1 desce =
LED 2, J2 sobe = LED 3, J2 desce = LED 4. É o jeito mais rápido de conferir a
ligação de cada botão.

### Sem monitor HDMI
```
python sw/tela_serial.py COM4
```
Mostra o jogo no notebook. Teclas: `W`/`S` jogador 1, setas jogador 2.
Na vitória aparece "JOGADOR n VENCEU!". **Feche com Esc.** O som só sai no
alto-falante da placa.

## 5. Se algo não funcionar

| Sintoma | O que fazer |
|---------|-------------|
| botão não mexe a raquete nem acende o LED | conferir o pino (tabela acima) e se o COM está num GND; tirar da protoboard e encaixar o jumper direto no pino |
| raquete sobe ou desce sozinha | o fio está no NC do microswitch: trocar para o NO |
| depois de tirar o USB, o jogo é a versão antiga e a serial fica muda | a flash tem outra versão: gravar com `build.py placa` e `gravar --flash` |
| gravação parada em `openFPGALoader` | algo estava usando a serial: cancelar, tirar e pôr o USB, fechar a `tela_serial.py` com Esc antes |
| `carregar.py` não acha a placa | trocar COM4 pelo número certo; fechar PuTTY e `tela_serial.py`; reconectar o USB |
| monitor diz "sem sinal" | outro monitor ou TV (alguns não aceitam 640×480); outro cabo |
| sem som | conferir o alto-falante no conector da placa; testar outro de 8 Ω |
