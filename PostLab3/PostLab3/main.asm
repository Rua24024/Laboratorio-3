/*
* postlab3.asm
*
* Creado: Sebastian Ruano
* Autor : Sebastian Ruano
* Descripción:
* - Cronómetro 00..59 (unidades y decenas) en 2 displays 7seg cableados en paralelo
*   usando multiplex por transistores.
* - Timer0 CTC ~10ms, actualización de segundos cada 1000ms.
* - Contador binario 4 bits en LEDs PB0..PB3 (independiente, ejemplo: muestra el hex también).
*/
/****************************************/
.include "M328PDEF.inc"

/****************************************/
.dseg
.org SRAM_START
d_10ms:     .byte 1        ; ticks 10ms (0..99)
uni:        .byte 1        ; unidades 0..9
dece:       .byte 1        ; decenas 0..5
mux:        .byte 1        ; 0=unidades, 1=decenas

/****************************************/
.cseg
.org 0x0000
RJMP RESET                  ; Salta a la rutina de reset al encender

.org 0x001C                 ; Timer0 COMPA
RJMP TMR0_ISR               ; Vector: salto a la ISR del Timer0

/****************************************/
// Configuración de la pila
RESET:
LDI     R16, LOW(RAMEND)    ; Carga parte baja del fin de RAM para inicializar SP
OUT     SPL, R16            ; Escribe SPL (stack pointer low)
LDI     R16, HIGH(RAMEND)   ; Carga parte alta del fin de RAM
OUT     SPH, R16            ; Escribe SPH (stack pointer high)
RJMP    SETUP               ; Ir a configuración general

/****************************************/
// Configuracion MCU
SETUP:
    CLR     R1              ; R1=0 (útil para ADC con carry y convenciones AVR)

    LDI     R16, (1<<DDB0)|(1<<DDB1)|(1<<DDB2)|(1<<DDB3)|(1<<DDB4)|(1<<DDB5) ; Define PB0..PB5 como salidas
    OUT     DDRB, R16       ; Aplica dirección de PORTB (salidas)

    LDI     R16, (1<<PB4)|(1<<PB5)      ; Prepara PB4/PB5 en 1 (enables apagados si PNP)
    OUT     PORTB, R16                  ; Apaga LEDs (PB0..PB3=0) y apaga enables (PB4..PB5=1)

    LDI     R16, (1<<DDD4)|(1<<DDD5)|(1<<DDD6)|(1<<DDD7) ; Define PD4..PD7 como salidas (segmentos a-d)
    OUT     DDRD, R16                   ; Aplica dirección de PORTD

    LDI     R16, (1<<DDC0)|(1<<DDC1)|(1<<DDC2) ; Define PC0..PC2 como salidas (segmentos e-g)
    OUT     DDRC, R16                   ; Aplica dirección de PORTC

    IN      R16, PORTD      ; Lee estado actual de PORTD
    ANDI    R16, 0x0F       ; Limpia nibble alto (PD4..PD7) para apagar a-d
    OUT     PORTD, R16      ; Escribe PORTD con segmentos a-d apagados
    IN      R16, PORTC      ; Lee estado actual de PORTC
    ANDI    R16, 0xF8       ; Limpia PC0..PC2 para apagar e-g
    OUT     PORTC, R16      ; Escribe PORTC con segmentos e-g apagados

    CLR     R16             ; R16=0 para inicializaciones
    STS     d_10ms, R16     ; ticks de 10ms = 0
    STS     uni, R16        ; unidades = 0
    STS     dece, R16       ; decenas = 0
    STS     mux, R16        ; estado multiplex = 0 (empieza mostrando unidades)

    LDI     R16, (1<<WGM01) ; Configura Timer0 en modo CTC (Clear Timer on Compare)
    OUT     TCCR0A, R16     ; Escribe TCCR0A (WGM01=1)
    LDI     R16, (1<<CS02)|(1<<CS00) ; Selecciona prescaler /1024 para Timer0
    OUT     TCCR0B, R16     ; Escribe TCCR0B (arranca Timer0 con prescaler)
    LDI     R16, 155        ; Valor de comparación para ~10ms con 16MHz/1024
    OUT     OCR0A, R16      ; Carga OCR0A (compare match A)
    CLR     R16             ; R16=0
    OUT     TCNT0, R16      ; Reinicia contador del Timer0 a 0

    LDI     R16, (1<<OCF0A) ; Máscara para limpiar bandera OCF0A
    OUT     TIFR0, R16      ; Limpia OCF0A escribiendo 1

    LDI     R16, (1<<OCIE0A) ; Habilita interrupción por compare match A
    STS     TIMSK0, R16      ; Escribe TIMSK0 (enables de interrupciones del Timer0)

    SEI                     ; Habilita interrupciones globales

/****************************************/
// Loop Infinito
MAIN_LOOP:
    RJMP MAIN_LOOP          ; Bucle infinito (toda la lógica está en la ISR)

/****************************************/
// NON-Interrupt subroutines

DIGITS_OFF:
    IN      R18, PORTB      ; Lee PORTB actual
    ORI     R18, (1<<PB4)|(1<<PB5) ; Coloca PB4 y PB5 en 1 (apaga ambos dígitos si PNP)
    OUT     PORTB, R18      ; Escribe PORTB con ambos dígitos apagados
    RET                     ; Regresa a quien llamó

UNITS_ON:
    IN      R18, PORTB      ; Lee PORTB actual
    ORI     R18, (1<<PB4)   ; Asegura PB4=1 (apaga el otro enable según cableado)
    ANDI    R18, 0xDF       ; Fuerza PB5=0 (enciende el dígito seleccionado si PNP ON=0)
    OUT     PORTB, R18      ; Actualiza PORTB con enable de unidades activo
    RET                     ; Regresa

TENS_ON:
    IN      R18, PORTB      ; Lee PORTB actual
    ORI     R18, (1<<PB5)   ; Asegura PB5=1 (apaga el otro enable según cableado)
    ANDI    R18, 0xEF       ; Fuerza PB4=0 (enciende el dígito seleccionado si PNP ON=0)
    OUT     PORTB, R18      ; Actualiza PORTB con enable de decenas activo
    RET                     ; Regresa

SEG7_WRITE:
    PUSH    R18             ; Guarda R18 porque se usará dentro de la subrutina
    PUSH    R19             ; Guarda R19 porque se usará dentro de la subrutina

    MOV     R18, R16        ; Copia el patrón (abcdefg) desde R16 a R18
    ANDI    R18, 0x0F       ; Aísla los 4 bits bajos (a-d)
    SWAP    R18             ; Mueve esos 4 bits al nibble alto
    ANDI    R18, 0xF0       ; Asegura que solo queden en PD4..PD7

    IN      R19, PORTD      ; Lee PORTD actual
    ANDI    R19, 0x0F       ; Limpia PD4..PD7 dejando intacto PD0..PD3
    OR      R19, R18        ; Inserta el patrón a-d en PD4..PD7
    OUT     PORTD, R19      ; Escribe PORTD con a-d actualizados

    MOV     R18, R16        ; Copia el patrón otra vez a R18
    LSR     R18             ; Desplaza para alinear e,f,g hacia bits 0..2
    LSR     R18             ; >>
    LSR     R18             ; >>
    LSR     R18             ; >> (total 4): ahora bit0=e bit1=f bit2=g
    ANDI    R18, 0x07       ; Aísla e-g en los 3 bits bajos

    IN      R19, PORTC      ; Lee PORTC actual
    ANDI    R19, 0xF8       ; Limpia PC0..PC2 dejando el resto intacto
    OR      R19, R18        ; Inserta e-g en PC0..PC2
    OUT     PORTC, R19      ; Escribe PORTC con e-g actualizados

    POP     R19             ; Restaura R19
    POP     R18             ; Restaura R18
    RET                     ; Regresa

SEG7_DECODE:
    PUSH    ZL              ; Guarda ZL (puntero Z)
    PUSH    ZH              ; Guarda ZH

    LDI     ZH, HIGH(TABLA*2) ; Carga parte alta de la dirección de la tabla en Flash
    LDI     ZL, LOW(TABLA*2)  ; Carga parte baja de la dirección de la tabla en Flash

    ADD     ZL, R16         ; Suma el índice (dígito) a ZL
    ADC     ZH, R1          ; Suma carry a ZH (R1=0) para direccionamiento correcto

    LPM     R16, Z          ; Lee desde memoria de programa (Flash) el patrón y lo deja en R16

    POP     ZH              ; Restaura ZH
    POP     ZL              ; Restaura ZL
    RET                     ; Regresa

/****************************************/
// Interrupt routines
TMR0_ISR:
    PUSH    R16             ; Guarda R16 (se usa dentro de la ISR)
    PUSH    R17             ; Guarda R17
    PUSH    R18             ; Guarda R18 (se usa para datos temporales)
    IN      R17, SREG       ; Copia SREG para conservar flags del CPU
    PUSH    R17             ; Guarda SREG en la pila

    RCALL   DIGITS_OFF      ; Apaga ambos dígitos antes de cambiar segmentos (evita “ghosting”)

    LDS     R16, mux        ; Carga estado de multiplex (0 unidades / 1 decenas)
    TST     R16             ; Prueba si mux es 0
    BREQ    SHOW_UNITS      ; Si mux=0, ir a mostrar unidades

SHOW_TENS:
    LDS     R16, dece       ; Carga el número de decenas
    RCALL   SEG7_DECODE     ; Convierte número a patrón 7seg en R16
    RCALL   SEG7_WRITE      ; Escribe el patrón a los pines de segmentos
    RCALL   TENS_ON         ; Habilita el display de decenas
    CLR     R16             ; Prepara mux=0
    STS     mux, R16        ; Guarda mux=0 (siguiente será unidades)
    RJMP    TIMEKEEP        ; Salta a la lógica de tiempo

SHOW_UNITS:
    LDS     R16, uni        ; Carga el número de unidades
    RCALL   SEG7_DECODE     ; Convierte a patrón 7seg
    RCALL   SEG7_WRITE      ; Actualiza segmentos
    RCALL   UNITS_ON        ; Habilita el display de unidades
    LDI     R16, 1          ; Prepara mux=1
    STS     mux, R16        ; Guarda mux=1 (siguiente será decenas)

TIMEKEEP:
    LDS     R16, d_10ms     ; Carga contador de ticks de 10ms
    INC     R16             ; d_10ms++
    CPI     R16, 100        ; ¿ya llegó a 100 ticks (~1s)?
    BRLO    SAVE_TICK       ; Si aún no, solo guardar y salir

    CLR     R16             ; Reinicia contador de ticks
    STS     d_10ms, R16     ; d_10ms=0

    LDS     R18, uni        ; Carga unidades
    INC     R18             ; unidades++
    CPI     R18, 10         ; ¿llegó a 10?
    BRLO    UNITS_OK        ; Si <10, guardar unidades y seguir

    CLR     R18             ; unidades=0
    STS     uni, R18        ; Guarda unidades=0

    LDS     R18, dece       ; Carga decenas
    INC     R18             ; decenas++
    CPI     R18, 6          ; ¿llegó a 6 (60s)?
    BRLO    TENS_OK         ; Si <6, guardar decenas y seguir

    CLR     R18             ; decenas=0
    STS     dece, R18       ; Guarda decenas=0
    STS     uni, R18        ; También reinicia unidades=0
    RJMP    LED_UPDATE      ; Actualiza LEDs y salir

TENS_OK:
    STS     dece, R18       ; Guarda decenas actualizadas
    RJMP    LED_UPDATE      ; Actualiza LEDs y salir

UNITS_OK:
    STS     uni, R18        ; Guarda unidades actualizadas

LED_UPDATE:
    LDS     R18, uni        ; Usa unidades como valor para LEDs (ejemplo simple)
    IN      R16, PORTB      ; Lee PORTB actual
    ANDI    R16, 0xF0       ; Mantiene PB4..PB7 (enables), limpia PB0..PB3 (LEDs)
    OR      R16, R18        ; Coloca el valor en PB0..PB3
    OUT     PORTB, R16      ; Escribe LEDs sin afectar enables
    RJMP    END_ISR         ; Ir a restaurar contexto

SAVE_TICK:
    STS     d_10ms, R16     ; Guarda d_10ms si aún no es 1 segundo

END_ISR:
    POP     R17             ; Recupera copia de SREG
    OUT     SREG, R17       ; Restaura flags del CPU
    POP     R18             ; Restaura R18
    POP     R17             ; Restaura R17
    POP     R16             ; Restaura R16
    RETI                    ; Retorna de interrupción

/****************************************/
TABLA:
    .DB 0x40,0x79,0x24,0x30,0x19,0x12,0x02,0x78
    .DB 0x00,0x10