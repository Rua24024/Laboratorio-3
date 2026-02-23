/*
* lab3.asm
*
* Creado: Sebastian Ruano
* Autor : Sebastian Ruano
* Descripción: lab 3
* Contador hexa de 4 bits con interrupciòn del TMR0. 
*/
/****************************************/
.include "M328PDEF.inc"                 

.dseg                                   
.org SRAM_START                         
d_10ms:     .byte   1               // Cuenta ticks de ~10ms (0..99)
hex:      .byte   1               // Contador HEX (0..15)
.cseg                                   
.org 0x0000                             // Dirección 0: vector de RESET

RJMP RESET

.org 0x001C
RJMP TMR0_ISR

/****************************************/
// Configuración de la pila
RESET:                                
LDI     R16, LOW(RAMEND)                
OUT     SPL, R16                        
LDI     R16, HIGH(RAMEND)               
OUT     SPH, R16  
                      
RJMP    SETUP

/****************************************/
// Configuracion MCU
SETUP:
    CLR     R1                          // R1 = 0

    ; ----- Display a-d en PD4..PD7 -----
    LDI     R16, (1<<DDD4)|(1<<DDD5)|(1<<DDD6)|(1<<DDD7)
    OUT     DDRD, R16                   // PD4..PD7 salida (PD0..PD3 quedan en 0)

    ; ----- Display e-g en PC0..PC2 -----
    LDI     R16, (1<<DDC0)|(1<<DDC1)|(1<<DDC2)
    OUT     DDRC, R16                   // PC0..PC2 salida

    ; Apagar segmentos 
    IN      R16, PORTD                  // leer PORTD
    ANDI    R16, 0x0F                   // limpiar PD4..PD7
    OUT     PORTD, R16                  // escribir PORTD
    IN      R16, PORTC                  // leer PORTC
    ANDI    R16, 0xF8                   // limpiar PC0..PC2
    OUT     PORTC, R16                  // escribir PORTC

    ; ----- Inicializar contadores -----
    CLR     R16							// 0 
    STS     d_10ms, R16             
    STS     hex, R16              

	; ----- Timer0 CTC /1024, ~10ms -----
    ; 16MHz /1024 = 15625 Hz 
    ; OCR0A=155 =>  9.984ms
    LDI     R16, (1<<WGM01)             // CTC (WGM01=1)
    OUT     TCCR0A, R16                 // TCCR0A
    LDI     R16, (1<<CS02)|(1<<CS00)    // prescaler /1024
    OUT     TCCR0B, R16                 // TCCR0B
    LDI     R16, 155                    // OCR0A para ~10ms
    OUT     OCR0A, R16                  // OCR0A
    CLR     R16
    OUT     TCNT0, R16                  // TCNT0 = 0

    ; limpiar bandera OCF0A
    LDI     R16, (1<<OCF0A)
    OUT     TIFR0, R16

    ; habilitar interrupción Compare Match A
    LDI     R16, (1<<OCIE0A)
    STS     TIMSK0, R16

    ; Mostrar 0 al inicio
    LDS     R16, hex
    RCALL   SEG7_DECODE                 // R16 
    RCALL   SEG7_WRITE                  // Mostrar patrón 

    SEI

/****************************************/
// Loop Infinito
MAIN_LOOP:                              
	// El loop infinito no tiene rutinas por las interrupciones
    RJMP    MAIN_LOOP                   // Regresar al loop principal

/****************************************/
// NON-Interrupt subroutines
SEG7_WRITE:
    PUSH    R18							// cargar registro
    PUSH    R19							// cargar registro

    ; ---- PORTD (a-d) ----
    MOV     R18, R16                    // copia patrón
    ANDI    R18, 0x0F                   // aislar a-d
    SWAP    R18                         // mover nibble bajo al alto
    ANDI    R18, 0xF0                   // quedarnos con PD4..PD7

    IN      R19, PORTD                  // leer PORTD actual
    ANDI    R19, 0x0F                   // limpiar PD4 al PD7
    OR      R19, R18                    // subir de a a d
    OUT     PORTD, R19                  // escribir PORTD

    ; ---- PORTC (e-g) ----
    MOV     R18, R16                    // copia patrón
    LSR     R18                         // >>1
    LSR     R18                         // >>2
    LSR     R18                         // >>3
    LSR     R18                         // >>4  (ahora bit0=e, bit1=f, bit2=g)
    ANDI    R18, 0x07                   // aislar 3 bits

    IN      R19, PORTC                  // leer PORTC actual
    ANDI    R19, 0xF8                   // limpiar PC0 al PC2
    OR      R19, R18                    // subir de e a g
    OUT     PORTC, R19                  // escribir PORTC

    POP     R19							// sacar dato
    POP     R18							// sacar dato
    RET									// regresar al inicio de la subrrutina

/****************************************/
// Interrupt routines
TMR0_ISR:
    PUSH    R16                         // guardar R16
    PUSH    R17                         // guardar R17
    IN      R17, SREG                   // guardar SREG
    PUSH    R17                         // push SREG

    ; ----- ticks_10ms++ -----
    LDS     R16, d_10ms					// cargar 
    INC     R16                         // aumentar
    CPI     R16, 100                    // revisar hasta llegar a 100 ms
    BRLO    ES_1S                       // saltar si es menor

    ; ----- Cada 1 segundo: resetear el contador de ms -----
    CLR     R16                         // 0
    STS     d_10ms, R16                   // almacenar 0 en el contador 

    LDS     R16, hex		            // cargar hex
    INC     R16                         // incrementar 
    ANDI    R16, 0x0F                   // de 0 a f
    STS     hex, R16					// almacenar hex

    RJMP    ACTUALIZAR_DISPLAY          // ir a actualizar display 

ES_1S:
    STS     d_10ms, R16				    // guardar ticks actualizado

ACTUALIZAR_DISPLAY:
    ; ----- Mostrar hex -----
    LDS     R16, hex                    // R16 igual al valor durante el incremento 
    RCALL   SEG7_DECODE                 // llamar a la subrrutina
    RCALL   SEG7_WRITE					// llamar a la subrrutina

    POP     R17                         // sacar dato de la pila
    OUT     SREG, R17                   // restaurar SREG
    POP     R17                         // sacar dato de R17
    POP     R16                         // sacar dato de R16
    RETI                                // regreso de la interrupcion

; --------- 7 segmentos ----------

SEG7_DECODE:
    PUSH    ZL                          // guardar ZL
    PUSH    ZH                          // guardar ZH

    LDI     ZH, HIGH(TABLA*2)		    // Z = tabla en Flash 
    LDI     ZL, LOW(TABLA*2)			// ZL

    ADD     ZL, R16                     // Z +
    ADC     ZH, R1                      // sumar si R1 es 0

    LPM     R16, Z                      // cargar memoria de programa

    POP     ZH                          // sacar dato de ZH
    POP     ZL                          // sacar dato de ZL
    RET                                 // volver
/****************************************/

TABLA:
    .DB 0x40,0x79,0x24,0x30,0x19,0x12,0x02,0x78
    .DB 0x00,0x10,0x08,0x03,0x46,0x21,0x06,0x0E
