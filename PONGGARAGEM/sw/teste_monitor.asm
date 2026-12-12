; Programa de teste do monitor (usado pelo tb/tb_os.v).
; O comando L carrega em 8800h; G executa: escreve "OI GAR-8" pela
; chamada de sistema escreve_texto (8009h) e o RET volta ao monitor.
; O tb_os confere os 16 bytes com M 8800: o último par é "38 0D" ('8' e Enter).
        ORG $8800
        LDX #msg
        CALL $8009              ; escreve_texto
        RET
msg:    DB "OI GAR-8",13,10,0
