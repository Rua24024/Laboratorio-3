/*
* Prelab3.asm
*
* Creado: Sebastian Ruano
* Autor : Sebastian Ruano
* Descripción: Prelab 3
* Contador binario 4 bits con 2 pushbuttons usando ON-CHANGE (PCINT)
* y pull-ups internos.
*/
/****************************************/
.include "M328PDEF.inc"                 

.dseg                                   
.org SRAM_START                         
flag_inc:   .byte 1                     // Bandera de incremento (1 = evento INC pendiente)
flag_dec:   .byte 1                     // Bandera de decremento (1 = evento DEC pendiente)

.cseg                                   
.org 0x0000                             // Dirección 0: vector de RESET
RJMP RESET                              // Saltar a la rutina de RESET

.org 0x000A                             // Vector de PCINT2_vect en ATmega328P (PORTD PCINT[23:16])
RJMP PCINT2_ISR                         // Saltar a la ISR de PCINT2

/****************************************/
// Configuración de la pila
RESET:                                  
LDI     R16, LOW(RAMEND)                
OUT     SPL, R16                        
LDI     R16, HIGH(RAMEND)               
OUT     SPH, R16                        

/****************************************/
// Configuracion MCU
SETUP:                                  // Etiqueta de configuración
    CLR     R1                          // R1 en 0 

    ; ----- LEDs PB0..PB3 salida -----
    LDI     R16, (1<<DDB0)|(1<<DDB1)|(1<<DDB2)|(1<<DDB3)  // Configurar PB0..PB3 como salidas
    OUT     DDRB, R16                   // Escribir DDRB (dirección de puerto B)
    CLR     R17                         // Contador en R17 = 0 
    OUT     PORTB, R17                  // Mostrar contador inicial (apagado) en PB0..PB3

    ; ----- Botones PD2/PD3 entrada con pull-up -----
    CBI     DDRD, 2                     // PD2 como entrada (bit 2 de DDRD = 0)
    CBI     DDRD, 3                     // PD3 como entrada (bit 3 de DDRD = 0)
    SBI     PORTD, 2                    // Activar pull-up interno en PD2 (PORTD2 = 1)
    SBI     PORTD, 3                    // Activar pull-up interno en PD3 (PORTD3 = 1)

    ; ----- Flags -----
    CLR     R16                         // R16 = 0
    STS     flag_inc, R16               // flag_inc = 0 (sin evento INC)
    STS     flag_dec, R16               // flag_dec = 0 (sin evento DEC)

    ; ----- Timer0 normal /64 para delays por polling -----
    LDI     R16, 0x00                   // R16 = 0x00
    OUT     TCCR0A, R16                 // Timer0 modo normal (WGM00/WGM01 = 0)
    LDI     R16, (1<<CS01)|(1<<CS00)    // Prescaler /64 para Timer0 (CS01=1, CS00=1)
    OUT     TCCR0B, R16                 // Aplicar prescaler en TCCR0B
    LDI     R16, (1<<TOV0)              // Máscara para limpiar bandera de overflow TOV0
    OUT     TIFR0, R16                  // Limpiar TOV0 escribiendo 1 (por si estaba seteada)

    ; ----- PCINT on-change en PD2/PD3 (PCINT18/19) -----
    LDI     R16, (1<<PCINT18)|(1<<PCINT19) // Habilitar PCINT18 (PD2) y PCINT19 (PD3)
    STS     PCMSK2, R16                 // Escribir máscara en PCMSK2 (grupo PCINT2)

    LDI     R16, (1<<PCIF2)             // Máscara para limpiar la bandera PCIF2
    OUT     PCIFR, R16                  // Limpiar PCIF2 escribiendo 1 en PCIFR

    LDI     R16, (1<<PCIE2)             // Habilitar interrupciones del grupo PCINT2 (PORTD)
    STS     PCICR, R16                  // Escribir PCICR (Pin Change Interrupt Control Register)

    SEI                                 // Habilitar interrupciones globales

/****************************************/
// Loop Infinito
MAIN_LOOP:                              

    ; ---------- INC ----------
    LDS     R16, flag_inc               // Cargar flag_inc en R16
    TST     R16                         // Probar si R16 es 0
    BREQ    CHECK_DEC                   // Si es 0, no hay INC pendiente -> revisar DEC

    CLR     R16                         // R16 = 0
    STS     flag_inc, R16               // Bajar flag_inc (evento atendido)

    INC     R17                         // Incrementar contador
    ANDI    R17, 0x0F                   // Mantener solo 4 bits 
    OUT     PORTB, R17                  // Mostrar en LEDs (PB0..PB3)

    ; esperar suelta estable PD2 (1 estable)
ESPERAR_SUELTA_INC:                     // Etiqueta esperar suelta INC
    SBIS    PIND, 2                     // Saltar si PD2 está en 1 (suelto)
    RJMP    ESPERAR_SUELTA_INC          // Si PD2=0, sigue presionado -> seguir esperando
    RCALL   DELAY_20MS                  // Esperar ~20ms para estabilidad
    SBIS    PIND, 2                     // Verificar de nuevo PD2=1 (sin rebote)
    RJMP    ESPERAR_SUELTA_INC          // Si volvió a 0 por rebote, repetir

    LDI     R16, (1<<PCIF2)             // Máscara para limpiar PCIF2
    OUT     PCIFR, R16                  // Limpiar bandera pendiente PCIF2
    LDI     R16, (1<<PCIE2)             // Rehabilitar grupo PCINT2
    STS     PCICR, R16                  // Escribir PCICR

CHECK_DEC:                              // Etiqueta para revisar decremento

    ; ---------- DEC ----------
    LDS     R16, flag_dec               // Cargar flag_dec en R16
    TST     R16                         // Probar si R16 es 0
    BREQ    MAIN_LOOP                   // Si es 0, no hay DEC pendiente -> volver al loop

    CLR     R16                         // R16 = 0
    STS     flag_dec, R16               // Bajar flag_dec (evento atendido)

    DEC     R17                         // Decrementar contador
    ANDI    R17, 0x0F                   // Mantener solo 4 bits (0..15)
    OUT     PORTB, R17                  // Mostrar en LEDs (PB0..PB3)

    ; esperar suelta estable PD3 (1 estable)
ESPERAR_SUELTA_DEC:                     // Etiqueta esperar suelta DEC
    SBIS    PIND, 3                     // Saltar si PD3 está en 1 
    RJMP    ESPERAR_SUELTA_DEC          // Si PD3=0, sigue presionado  seguir esperando
    RCALL   DELAY_20MS                  // Esperar ~20ms para estabilidad
    SBIS    PIND, 3                     // Verificar de nuevo PD3=1 
    RJMP    ESPERAR_SUELTA_DEC          // Si volvió a 0 por rebote, repetir

    LDI     R16, (1<<PCIF2)             // Máscara para limpiar PCIF2
    OUT     PCIFR, R16                  // Limpiar bandera pendiente PCIF2
    LDI     R16, (1<<PCIE2)             // Rehabilitar grupo PCINT2
    STS     PCICR, R16                  // Escribir PCICR

    RJMP    MAIN_LOOP                   // Regresar al loop principal

/****************************************/
// NON-Interrupt subroutines
DELAY_20MS:                             // Subrutina de delay ~20ms
    LDI     R20, 20                     // Cargar contador de 20 overflows 
ESPERA_OVERFLOW_20MS:                   // Etiqueta de espera por overflow
    IN      R16, TIFR0                  // Leer registro de banderas del Timer0
    SBRS    R16, TOV0                   // Saltar si TOV0 está en 1 
    RJMP    ESPERA_OVERFLOW_20MS        // Si no overflow, seguir esperando
    LDI     R16, (1<<TOV0)              // Preparar máscara para limpiar TOV0
    OUT     TIFR0, R16                  // Limpiar TOV0 escribiendo 1
    DEC     R20                         // Decrementar contador de overflows
    BRNE    ESPERA_OVERFLOW_20MS        // Si no llegó a 0, repetir
    RET                                 // Retornar de la subrutina

/****************************************/
// Interrupt routines
PCINT2_ISR:                             // ISR para PCINT2 cambios en PORTD
    PUSH    R16                         // Guardar R16 en la pila
    IN      R16, SREG                   // Copiar SREG a R16
    PUSH    R16                         // Guardar SREG en la pila

    CLR     R16                         // R16 = 0
    STS     PCICR, R16                  // Deshabilitar PCINT2 para evitar rebotes

    ; leer pines y decidir qué botón está presionado (0)
    IN      R16, PIND                   // Leer estado actual de PIND 

    ; si PD2 == 0 -> INC
    SBIC    PIND, 2                     // Si PD2=1, saltar 
    RJMP    VERIFICAR_DEC_ISR           // Ir a revisar DEC
    LDI     R16, 1                      // Cargar 1 en R16
    STS     flag_inc, R16               // flag_inc = 1 
    RJMP    FIN_ISR                     // Salir de la ISR

VERIFICAR_DEC_ISR:                      // Etiqueta para revisar DEC
    ; si PD3 == 0 -> DEC
    SBIC    PIND, 3                     // Si PD3=1, saltar 
    RJMP    FIN_ISR                     // Si no está presionado, salir
    LDI     R16, 1                      // Cargar 1 en R16
    STS     flag_dec, R16               // flag_dec = 1 

FIN_ISR:                                // Fin de ISR
    POP     R16                         // Recuperar SREG guardado
    OUT     SREG, R16                   // Restaurar SREG
    POP     R16                         // Recuperar R16 original
    RETI                                // Retornar de interrupción

/**************************************** las interrupciones no necesitan que el loop tenga info/

