"""Mostra no PC a tela do Pong que roda na placa, pela serial (sem HDMI).

    python sw/tela_serial.py COM4

O Pong manda a cada quadro: FF BX BY R1 R2 P1 P2 BT+DEMO (9600 bps).
As teclas viram os botões e vão para a placa como 80h + bits:
W/S jogador 1, setas jogador 2. Esc fecha (e manda FF, que desliga o espelho).
"""
import sys
import time
import tkinter as tk
import serial
from emulador import desenha, LEDS_Y


class Estado:                       # o que desenha() lê do emulador
    def __init__(self):
        self.portas = {0x80: 79, 0x81: 59, 0x82: 52, 0x83: 52, 0x84: 0, 0x85: 0, 0x86: 0xFF}
        self.leds = 0


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    porta = serial.Serial(sys.argv[1], 9600, timeout=0)
    est, buf = Estado(), bytearray()
    raiz = tk.Tk()
    raiz.title('GAR-8 — tela pela serial')
    tela = tk.Canvas(raiz, width=640, height=LEDS_Y + 36, bg='black', highlightthickness=0)
    tela.pack()
    tela.create_rectangle(0, LEDS_Y, 640, LEDS_Y + 36, fill='#181818', width=0)
    raiz.bind('<Escape>', lambda e: raiz.destroy())
    teclas = {'w': 2, 's': 4, 'Up': 8, 'Down': 16}
    apertadas = set()
    raiz.bind('<KeyPress>', lambda e: apertadas.add(e.keysym.lower() if len(e.keysym) == 1 else e.keysym))
    raiz.bind('<KeyRelease>', lambda e: apertadas.discard(e.keysym.lower() if len(e.keysym) == 1 else e.keysym))

    def atualiza():
        porta.write(bytes([0x80 | sum(b for k, b in teclas.items() if k in apertadas)]))
        buf.extend(porta.read(4096))
        fim = buf.rfind(b'\xff')
        while fim >= 0 and len(buf) - fim < 8:          # último quadro ainda incompleto
            fim = buf.rfind(b'\xff', 0, fim)
        if fim >= 0:
            q = buf[fim + 1:fim + 8]
            for p, v in zip(range(0x80, 0x86), q):
                est.portas[p] = v
            est.portas[0x86] = 0x1F if q[6] & 1 else 0xFF   # ciano no demo
            vencedor = 1 if q[4] >= 10 else 2 if q[5] >= 10 else 0
            if vencedor:                # o quadro não traz a cor: imita a vitória do pong.asm
                est.portas[0x86] = 0xFC if int(time.time() * 4) & 1 else 0x1C
            est.leds = q[6]
            del buf[:fim + 8]
            desenha(tela, est)
            if vencedor:
                tela.create_text(320, 300, text=f'JOGADOR {vencedor} VENCEU!', tags='jogo',
                                 fill='#ffff55', font=('Consolas', 36, 'bold'))
        raiz.after(15, atualiza)
    atualiza()
    raiz.mainloop()
    porta.write(b'\xff')               # desliga o espelho: a gravação JTAG trava a ponte USB se a placa estiver mandando
    porta.flush()


if __name__ == '__main__':
    main()
