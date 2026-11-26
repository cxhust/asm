; MONITOR SOURCE CODE FOR 8088 MICROPROCESSOR KIT
; COPYRIGHT (C) 2016 WICHIT SIRICHOTE
; 
; MON88.ASM
; ASSEMBLED WITH C32 CROSS ASSEMBLER


;  9 SEPTEMBER 2015 CHANGE GPIO1'S LOCATION FROM 100H TO 00
;                   USING GPIO1 WITH SIMPLE 8-BIT ADDRESS WILL BE EASIER
;  30 MAY 2016      ADJUST BEEP FREQUENCY
;  3 June 2016      change XTAL to 14.318MHz
;  5 June 2016      test software UART at 4800 bit/s
;  10 June 2016     change xtal to 12MHz
;  15 June 2016     test software UART 2400 bit/s
;  16 june 2016     add serial commands
;  27 june 2016     add lcd drivers, test key (17H),offset16(18H),offset8(1AH)
;  28 june 2016     add offset calculation for 16-bit and 8-bit 
;  24 Aug 2016      add far call /ret for calling from lowest space 

; 13 June 2025      add 10ms led running with test key
;                   fix serial loading with CR detection


           CPU     "8086.TBL"      ; CPU TABLE
           HOF     "INT8"         ; HEX OUTPUT FORMAT


PORT0		EQU 100H ; INPUT PORT, UART RXD BIT7, USER KEY S21
PORT1		EQU 1	; DIGIT CONTROL
PORT2		EQU 2	; SEGMENT 
PORT3		EQU 3	; BI-COLOR LED, UART TXD BIT2, SPEAKER BIT3
GPIO1		EQU 0   ; CHANGE LOCATION OF GPIO1 FROM 100 TO 0

LCD             EQU 200H
USER		EQU 300H
USER_STACK      EQU 0FE00H
SYSTEM_STACK    EQU 0FF00H

system_ram    equ 0ff00h       ;

Esc     equ 1bh
eos	equ 0
cr	equ 13
lf	equ 10

command_write  equ 0
command_read   equ 2
data_write     equ 1
data_read      equ 3
busy           equ 80h



    org system_ram

sram_pointer dfs 2      ; 16-bit pointer
bcs        dfs 1        ; byte check sum
bcs_error  dfs 1        ; byte check sum = 1 error

USER_FLAG   dfs 2
USER_IP     dfs 2
USER_CS     dfs 2
user_ds     dfs 2
user_es     dfs 2
user_ss     dfs 2
user_sp     dfs 2


user_ax     dfs 2
user_bx     dfs 2
user_cx     dfs 2
user_dx     dfs 2
user_bp     dfs 2
user_si     dfs 2
user_di     dfs 2

long_i     dfs 4        ; general 32-bit counter
long_j     dfs 4
long_k     dfs 4

BUFFER     DFS 16       ; 16-BYTE BUFFER DISPLAY 
CURRENTAD  DFS 2        ; CURRENT DISPLAY ADDRESS

STATE      DFS 1        ; DISPLAY STATE FOR ADDRESS AND DATA FILED

; STATE=3 OFFSET16 CALCULATION
; STATE=4 OFFSET8 CALCULATION


COUNTER1   DFS 1        ; FOR ENTERING ADDRESS OR DATA MODE

SAVE_SYSTEM_STACK DFS 2
WARMCODE   DFS 2 	
command    dfs 1         ; serial command
flag1      dfs 1         ; user flag
                       ; flag1.0 Space key was pressed
                       ; flag1.1 Enter key was pressed  
beep_flag dfs 1        ; beep/no beep

start_address dfs 2	; for offset calculation
destination   dfs 2



	   
        org 0C000h

start:  	
	CLI                             ; DISABLE INTERRUPTS

           xor ax,ax
           mov si,ax
           mov di,ax

           mov ax,SYSTEM_STACK       ;top_of_stack    ; set top of stack
           mov sp,ax

        
	MOV DX,2
	MOV AL,0
	OUT DX,AL
	
	MOV AL,0FFH
	MOV DX,1
	OUT DX,AL

      	
; FILL INTERRUPT VECTORS TO POINT TO UNWANTED INTERRUPT SO THAT STRAY
; INTERRUPTS DO NOT CAUSE THE BOARD HANG


	MOV     DI, 0                   ; START AT 0 (ASSUMES DS IS SET UP)
	MOV     CX, 255                 ; DO 256 TIMES ; left the last vector for user experiment
FILL_A:
        MOV     word ptr [DI], UNWANTED_INT
	ADD     DI, 4                   ; FILL OFFSETS
	LOOP    FILL_A

	MOV     DI, 2                   ; START AT 2
	MOV     CX, 255                 ; DO 256 TIMES
FILL_B:
        MOV     word ptr [DI], 0000h
	ADD     DI, 4                   ; FILL SEGMENTS
	LOOP    FILL_B


; INSERT VECTOR FOR INT 3 INSTRUCTION (WITH HEX CODE $CC) 

	MOV AX,SERVICE_BREAK
	MOV [000CH],AX	; SERVICE ADDRESS FOR INT 3
	MOV AX,0F000H	; CS SEGMENT FOR MONTIOR ROM
	MOV [000EH],AX

; INSERT VECTOR FOR INT 1 TRAP 

        MOV AX,SERVICE_BREAK
	MOV [0004H],AX	; SERVICE ADDRESS FOR INT 2
	MOV AX,0F000H	; CS SEGMENT FOR MONTIOR ROM
	MOV [0006H],AX


	MOV AL,0FFH
	MOV DX,GPIO1
	OUT DX,AL

	CALL INIT
	CALL CLR_DISPLAY

	MOV AL,7FH
	MOV [BUFFER+6],AL
	MOV AL,3FH
	MOV [BUFFER+5],AL
	MOV AL,7FH
	MOV [BUFFER+4],AL
	MOV [BUFFER+3],AL


	MOV AX,[WARMCODE]
	CMP AX,0AA99H
	JE WARM_BOOT
	MOV AX,0AA99H
	MOV [WARMCODE],AX

	MOV AL,07	; TEST BICOLOR LED 
	OUT PORT3,AL

	CALL SHOW_MSG
	CALL BEEP
  
WARM_BOOT

	MOV	DX,2
	MOV     AL,4FH
	;OUT	DX,AL
	
	MOV	DX,1
	MOV	AL,0FEH
	OUT     DX,AL

	MOV     AL,0
	MOV     DX,GPIO1
	OUT     DX,AL   ; TURN OFF GPIO1 LED

	MOV AL,04	; TURN OFF BICOLOR LED 
	OUT PORT3,AL

	;CALL READ_MEMORY

     
MAIN    MOV SI, BUFFER
        CALL SCAN1
        CMP AH,-1
	JNE CHK_REP
	JMP SKIP1

CHK_REP MOV DX,PORT0
	IN AL,DX
        AND AL,40H
	JZ SKIP2
	JMP MAIN

; PUT SOME DELAY FOR REPEAT KEY THAT PRESSED
SKIP2   MOV CX,30

SKIP3	PUSH CX
	MOV SI,BUFFER
	CALL SCAN1
	POP CX
	LOOP SKIP3
SKIP1
	CALL DELAY    ; key released
	call delay

UNTIL_PRESS

	MOV SI,BUFFER
	CALL SCAN1
	CMP AH,-1
	JE  UNTIL_PRESS

        CALL DELAY
	CALL BEEP

; CONVERT SCAN CODE TO INTERNAL CODE

	MOV SI,KEYTAB
	MOV AL,AH
	MOV AH,0
	ADD SI,AX
	SEG CS
	MOV AL,[SI]

	;out gpio1,al  ; check internal code 
         
        CMP AL,10H
	JGE FUNCTIONS

; HEX KEY PRESSED

	CALL KEYHEX

	jmp MAIN

; FUNCTIONS KEY PRESSED

FUNCTIONS

	CMP AL,13H	; KEY ADDRESS
	JNE FUNC1
	CALL KEY_ADDRESS
	JMP MAIN

FUNC1   CMP AL,12H     ; KEY DATA
	JNE FUNC2
	CALL KEY_DATA
	JMP MAIN

FUNC2   CMP AL,20H     ; KEY + 
        JNE FUNC3
	CALL KEY_PLUS
	JMP MAIN

FUNC3   CMP AL,19H    ; KEY -
        JNE FUNC4
	CALL KEY_MINUS
	JMP MAIN

FUNC4   CMP AL,10H	; KEY IP
	JNE FUNC5
	CALL KEY_IP
	JMP MAIN

FUNC5	CMP AL,11H	; KEY REG
	JNE FUNC6
	CALL KEY_REG
	JMP MAIN

FUNC6   CMP AL,21H	; KEY GO
	JNE FUNC7
	CALL KEY_GO
	JMP MAIN

FUNC7   CMP AL,22H	; KEY STEP
        JNE FUNC8
	CALL KEY_STEP
	JMP MAIN

FUNC8   CMP AL,24H	; KEY INSERT	
	JNE FUNC9
	CALL KEY_INS
	JMP MAIN

FUNC9   CMP AL,23H	; KEY DELETE
	JNE FUNC10
	CALL KEY_DEL
	jmp main

FUNC10  CMP AL,40H
        JNE FUNC11
	CALL TERMINAL

FUNC11  cmp al,17h
        jne func12
	call test_key
        jmp main

func12  cmp al,18h             ; KEY OFFSET16
        jne func13
	call offset_16
	jmp main

func13  CMP AL,1AH             ; KEY OFFSET8
        JNE FUNC14
	CALL OFFSET_8
	JMP MAIN

FUNC14  NOP                   ; ADD MORE FUNCTIONS HERE

	JMP MAIN





;*****************************************************************************

offset_16 mov bx,[currentad]
          mov [start_address],bx 
	
	  mov al,3
	  mov [state],al    ; set state to 3 for offset 16 calculation

	  MOV AL,0
	  MOV [COUNTER1],AL

	  mov al,40h
	  mov [buffer+1],al
	  mov al,5Eh
	  mov [buffer],al

	  MOV AL,[BUFFER+3]
	  OR  AL,80H
	  MOV [BUFFER+3],AL
	
	  MOV AL,[BUFFER+4]
	  OR  AL,80H
	  MOV [BUFFER+4],AL

	  MOV AL,[BUFFER+5]
	  OR  AL,80H
	  MOV [BUFFER+5],AL

	  MOV AL,[BUFFER+6]
	  OR  AL,80H
	  MOV [BUFFER+6],AL

	  ret


OFFSET_8  mov bx,[currentad]
          mov [start_address],bx 
	
	  mov al,4
	  mov [state],al    ; set state to 4 for offset 8 calculation

	  MOV AL,0
	  MOV [COUNTER1],AL

	  mov al,40h
	  mov [buffer+1],al
	  mov al,5Eh
	  mov [buffer],al

	  MOV AL,[BUFFER+3]
	  OR  AL,80H
	  MOV [BUFFER+3],AL
	
	  MOV AL,[BUFFER+4]
	  OR  AL,80H
	  MOV [BUFFER+4],AL

	  MOV AL,[BUFFER+5]
	  OR  AL,80H
	  MOV [BUFFER+5],AL

	  MOV AL,[BUFFER+6]
	  OR  AL,80H
	  MOV [BUFFER+6],AL

	  ret















DELAY	MOV CX,100
	LOOP $
	RET

; DELETE BYTE AT THE CURRENT ADDRESS

KEY_DEL	MOV SI,[CURRENTAD]
	
	MOV DI,SI
	ADD DI,1024
	
DELETE	MOV AL,[SI+1]
	MOV [SI],AL
	INC SI
	CMP SI,DI
	JNE DELETE
	
	CALL READ_MEMORY
	RET

; INSERT BYTE FROM THE CURRENT ADDRESS

KEY_INS	MOV SI,[CURRENTAD]
	INC SI
	
	MOV DI,SI
	ADD DI,1024
	
INSERT1	MOV AL,[DI-1]
	MOV [DI],AL
	DEC DI
	CMP SI,DI
	JNE INSERT1
	MOV AL,0
	MOV [DI],AL
	MOV [CURRENTAD],DI
	CALL READ_MEMORY
	RET


;*****************************************************************************
COMPUTE_OFFSET16
        
	MOV DX,[CURRENTAD] ; GET DESTINATION ADDRESS
	MOV BX,[START_ADDRESS] ;
	ADD BX,2
	SUB DX,BX
	MOV DI,[START_ADDRESS]
	
	MOV [DI],DX
	
	MOV [CURRENTAD],DI
	MOV AL,1
	MOV [STATE],AL
	CALL READ_MEMORY
	RET
        

COMPUTE_OFFSET8
        
	MOV DX,[CURRENTAD] ; GET DESTINATION ADDRESS
	MOV BX,[START_ADDRESS] ;
	ADD BX,1
	SUB DX,BX
	MOV DI,[START_ADDRESS]
	                   ; HERE IS FOR OFFEST BYTE LOCATION
	MOV [DI],DL            ; WRITE ONLY LOW BYTE
	
	MOV [CURRENTAD],DI
	MOV AL,1
	MOV [STATE],AL
	CALL READ_MEMORY
	RET
        
;*****************************************************************************************


; JUMP FROM MONITOR PROGRAM TO USER PROGRAM WITH CS=0000
; STATE=3 COMPUTE OFFSET16
; STATE=4 COMPUTE OFFSET8

KEY_GO  MOV AL,[STATE]
        CMP AL,3
	JNE CHECK_GO4
	CALL COMPUTE_OFFSET16
	RET

CHECK_GO4
        CMP AL,4
	JNE CHECK_GO5
	CALL COMPUTE_OFFSET8
	RET

CHECK_GO5

        MOV AX,SP
	MOV [SAVE_SYSTEM_STACK],AX

	MOV AX,[USER_STACK]
	MOV SP,AX           ; LOAD SP WITH USER STACK

	MOV AX,[USER_CS]
	PUSH AX
	MOV AX,[USER_IP]
	PUSH AX

	MOV AX,[USER_DI]
	PUSH AX
	MOV AX,[USER_SI]
	PUSH AX
	MOV AX,[USER_BP]
	PUSH AX
	MOV AX,[USER_DX]
	PUSH AX
	MOV AX,[USER_CX]
	PUSH AX
	MOV AX,[USER_BX]
	PUSH AX
	MOV AX,[USER_AX]
	PUSH AX



	POP AX
	POP BX
	POP CX
	POP DX
	POP BP
	POP SI
	POP DI
	RETF		; JUMP TO USER PROGRAM WITH CS = 0000



; JUMP FROM MONITOR PROGRAM TO USER PROGRAM WITH CS=0000 and SET TRAP FLAG

KEY_STEP 
        MOV AX,SP
	MOV [SAVE_SYSTEM_STACK],AX

	MOV AX,[USER_STACK]
	MOV SP,AX           ; LOAD SP WITH USER STACK

	PUSHF

; SET TRAP FLAG

        MOV BP,SP
	OR WORD PTR[BP+0],100H

	MOV AX,[USER_CS]
	PUSH AX
	MOV AX,[USER_IP]
	PUSH AX

	MOV AX,[USER_DI]
	PUSH AX
	MOV AX,[USER_SI]
	PUSH AX
	MOV AX,[USER_BP]
	PUSH AX
	MOV AX,[USER_DX]
	PUSH AX
	MOV AX,[USER_CX]
	PUSH AX
	MOV AX,[USER_BX]
	PUSH AX
	MOV AX,[USER_AX]
	PUSH AX



	POP AX
	POP BX
	POP CX
	POP DX
	POP BP
	POP SI
	POP DI
	IRET		; JUMP TO USER PROGRAM WITH CS = 0000 AND SET TRAP FLAG


; KEY REGISTERS

KEY_REG MOV AL,2
	MOV [STATE],AL
	CALL CLR_DISPLAY
	MOV AL,50H
	MOV [BUFFER+5],AL
	MOV AL,79H
	MOV [BUFFER+4],AL
	MOV AL,6FH
	MOV [BUFFER+3],AL
	RET




KEY_IP  MOV AL,0
	MOV [STATE],AL
	MOV BX,[USER_IP]
	MOV [CURRENTAD],BX
	CALL READ_MEMORY
	RET


KEY_PLUS
       MOV AL,0
       MOV [STATE],AL
       MOV [COUNTER1],AL
       MOV AX,[CURRENTAD]
       INC AX
       MOV [CURRENTAD],AX
       CALL READ_MEMORY
       RET

KEY_MINUS
       MOV AL,0
       MOV [STATE],AL
       MOV [COUNTER1],AL
       MOV AX,[CURRENTAD]
       DEC AX
       MOV [CURRENTAD],AX
       CALL READ_MEMORY
       RET


KEY_DATA
	MOV AL,0
	MOV [STATE],AL
	MOV [COUNTER1],AL
	CALL READ_MEMORY
	RET



KEY_ADDRESS

	MOV AL,1
	MOV [STATE],AL
	MOV AL,0
	MOV [COUNTER1],AL

        CALL READ_MEMORY

	RET


;----------------------------------KEYHEX------------------------------------

; ENTRY: AL = HEX KEY PRESSED

KEYHEX   MOV AH,[STATE]
	 CMP AH,1
	 JNE KEYHEX1
	 CALL ENTER_ADDRESS
	 RET

KEYHEX1  CMP AH,0
	 JNE KEYHEX2
	 CALL ENTER_DATA
	 RET

KEYHEX2	 CMP AH,2
	 JNE KEYHEX3
	 CALL REG_DISPLAY
	 RET

KEYHEX3  CMP AH,3
         JNE KEYHEX4
	 CALL ENTER_DESTINATION
	 RET

KEYHEX4  CMP AH,4
         JNE KEYHEX5
	 CALL ENTER_DESTINATION
	 RET

KEYHEX5  NOP


         RET

; REG KEY DISPLAY USER REGISTERS
; USE WITH HEX KEY

REG_DISPLAY CMP AL,0
	    JNE REG1
	    CALL DISPLAY_AX
	    RET

REG1	    CMP AL,1
	    JNE REG2
	    CALL DISPLAY_BX
	    RET

REG2	    CMP AL,2
	    JNE REG3
	    CALL DISPLAY_CX
	    RET
	  
REG3        CMP AL,3
	    JNE REG4
	    CALL DISPLAY_DX
	    RET

REG4	    CMP AL,4
	    JNE REG5
	    CALL DISPLAY_SP
	    RET

REG5	    CMP AL,5
	    JNE REG6
	    CALL DISPLAY_BP
	    RET

REG6	    CMP AL,6
	    JNE REG7
	    CALL DISPLAY_SI
	    RET
REG7	    CMP AL,7
	    JNE REG8
	    CALL DISPLAY_DI
	    RET

REG8	    CMP AL,8
	    JNE REG9
	    CALL DISPLAY_CS
	    RET

REG9	    CMP AL,9
	    JNE REG10
	    CALL DISPLAY_DS
	    RET

REG10	    CMP AL,0AH
            JNE REG11
	    CALL DISPLAY_SS
	    RET

REG11	    CMP AL,0BH
            JNE REG12
	    CALL DISPLAY_ES
	    RET

REG12       CMP AL,0CH
            JNE REG13
	    CALL DISPLAY_FLAG
	    RET

REG13       NOP

	    RET



;-------------------------DISPLAY USER REGISTERS---------------------------
DISPLAY_AX  CALL CLR_DISPLAY
            MOV AX,[USER_AX]
	    CALL WORD2LED

	    MOV AL,77H
	    MOV [BUFFER+1],AL
	    MOV AL,64H
	    MOV [BUFFER],AL
	    RET

DISPLAY_BX  CALL CLR_DISPLAY
            MOV AX,[USER_BX]
	    CALL WORD2LED

	    MOV AL,7CH
	    MOV [BUFFER+1],AL
	    MOV AL,64H
	    MOV [BUFFER],AL
	    RET

DISPLAY_CX  CALL CLR_DISPLAY
            MOV AX,[USER_CX]
	    CALL WORD2LED

	    MOV AL,39H
	    MOV [BUFFER+1],AL
	    MOV AL,64H
	    MOV [BUFFER],AL
	    RET
	    
DISPLAY_DX  CALL CLR_DISPLAY
            MOV AX,[USER_DX]
	    CALL WORD2LED

	    MOV AL,5EH
	    MOV [BUFFER+1],AL
	    MOV AL,64H
	    MOV [BUFFER],AL
	    RET	    	

DISPLAY_SP  CALL CLR_DISPLAY
            MOV AX,[USER_SP]
	    CALL WORD2LED

	    MOV AL,6DH
	    MOV [BUFFER+1],AL
	    MOV AL,73H
	    MOV [BUFFER],AL
	    RET	    
	    
DISPLAY_BP  CALL CLR_DISPLAY
            MOV AX,[USER_BP]
	    CALL WORD2LED

	    MOV AL,7CH
	    MOV [BUFFER+1],AL
	    MOV AL,73H
	    MOV [BUFFER],AL
	    RET	    
	    
DISPLAY_SI  CALL CLR_DISPLAY
            MOV AX,[USER_SI]
	    CALL WORD2LED

	    MOV AL,6DH
	    MOV [BUFFER+1],AL
	    MOV AL,30H
	    MOV [BUFFER],AL
	    RET	    
	    
DISPLAY_DI  CALL CLR_DISPLAY
            MOV AX,[USER_DI]
	    CALL WORD2LED

	    MOV AL,5EH
	    MOV [BUFFER+1],AL
	    MOV AL,30H
	    MOV [BUFFER],AL
	    RET	    	

DISPLAY_CS  CALL CLR_DISPLAY
            MOV AX,[USER_CS]
	    CALL WORD2LED

	    MOV AL,39H
	    MOV [BUFFER+1],AL
	    MOV AL,6DH
	    MOV [BUFFER],AL
	    RET	    

DISPLAY_DS  CALL CLR_DISPLAY
            MOV AX,[USER_DS]
	    CALL WORD2LED

	    MOV AL,5EH
	    MOV [BUFFER+1],AL
	    MOV AL,6DH
	    MOV [BUFFER],AL
	    RET	    

DISPLAY_SS  CALL CLR_DISPLAY
            MOV AX,[USER_SS]
	    CALL WORD2LED

	    MOV AL,6DH
	    MOV [BUFFER+1],AL
	    MOV AL,6DH
	    MOV [BUFFER],AL
	    RET	    

DISPLAY_ES  CALL CLR_DISPLAY
            MOV AX,[USER_ES]
	    CALL WORD2LED

	    MOV AL,79H
	    MOV [BUFFER+1],AL
	    MOV AL,6DH
	    MOV [BUFFER],AL
	    RET	    

DISPLAY_FLAG CALL CLR_DISPLAY
            MOV AX,[USER_FLAG]

 	    CALL WORD2LED
	    
	    MOV AL,71H
	    MOV [BUFFER+1],AL
	    MOV AL,38H
	    MOV [BUFFER],AL
	    RET	 















; ENTER DATA FIELD
; SELECT FIRST 64KB RAM WITH DATA SEGMENT REGISTER
;

ENTER_DATA  MOV AH,[COUNTER1]
	    CMP AH,0
	    JNZ SHIFT_DATA
	    MOV AH,1
	    MOV [COUNTER1],AH

	    MOV SI,[CURRENTAD]
	    MOV AH,0
	    MOV [SI],AH

SHIFT_DATA  MOV CL,4
	    MOV SI,[CURRENTAD]
	    MOV BL,[SI]
	    SAL BL,CL
	    OR BL,AL
	    MOV [SI],BL
	    
	    CALL READ_MEMORY
	    RET






; ENTER ADDRESS FIELD

ENTER_ADDRESS   MOV AH,[COUNTER1]
		CMP AH,0
		JNZ SHIFT_ADDRESS
		MOV AH,1
		MOV [COUNTER1],AH

		MOV BX,0
		MOV [CURRENTAD],BX

SHIFT_ADDRESS   MOV CL,4
		MOV BX,[CURRENTAD]
		SAL BX,CL
		OR  BL,AL
		MOV [CURRENTAD],BX

		MOV [USER_IP],BX

		CALL READ_MEMORY

		RET

; ENTER ADDRESS FIELD

ENTER_DESTINATION  MOV AH,[COUNTER1]
		CMP AH,0
		JNZ SHIFT_ADDRESS1
		MOV AH,1
		MOV [COUNTER1],AH

		MOV BX,0
		MOV [CURRENTAD],BX

SHIFT_ADDRESS1   MOV CL,4
		MOV BX,[CURRENTAD]
		SAL BX,CL
		OR  BL,AL
		MOV [CURRENTAD],BX

		;MOV [USER_IP],BX

		MOV AX,[CURRENTAD]
	        CALL WORD2LED
		
		MOV AL,[BUFFER+3]
		OR  AL,80H
		MOV [BUFFER+3],AL
	
		MOV AL,[BUFFER+4]
		OR  AL,80H
		MOV [BUFFER+4],AL

		MOV AL,[BUFFER+5]
		OR  AL,80H
		MOV [BUFFER+5],AL

		MOV AL,[BUFFER+6]
		OR  AL,80H
		MOV [BUFFER+6],AL

		RET












; GET CURRENT IP

READ_MEMORY
        MOV AX,[CURRENTAD]
	MOV SI,AX
	MOV AL,[SI]
	PUSH AX

	MOV AX,[CURRENTAD]
	CALL WORD2LED

	POP AX
	CALL BYTE2LED

	MOV AL,[STATE]
	CMP AL,0
	JNE MODE1

MODE0				; DATA DISPLAY
	MOV AL,[BUFFER+3]
	AND  AL,7FH
	MOV [BUFFER+3],AL
	
	MOV AL,[BUFFER+4]
	AND  AL,7FH
	MOV [BUFFER+4],AL

	MOV AL,[BUFFER+5]
	AND  AL,7FH
	MOV [BUFFER+5],AL

	MOV AL,[BUFFER+6]
	AND  AL,7FH
	MOV [BUFFER+6],AL

	MOV AL,[BUFFER]
	OR  AL,80H
	MOV [BUFFER],AL

	MOV AL,[BUFFER+1]
	OR  AL,80H
	MOV [BUFFER+1],AL
        RET

MODE1
	MOV AL,[BUFFER+3]
	OR  AL,80H
	MOV [BUFFER+3],AL
	
	MOV AL,[BUFFER+4]
	OR  AL,80H
	MOV [BUFFER+4],AL

	MOV AL,[BUFFER+5]
	OR  AL,80H
	MOV [BUFFER+5],AL

	MOV AL,[BUFFER+6]
	OR  AL,80H
	MOV [BUFFER+6],AL

	MOV AL,[BUFFER]
	AND  AL,7FH
	MOV [BUFFER],AL

	MOV AL,[BUFFER+1]
	AND  AL,7FH
	MOV [BUFFER+1],AL
	RET





; SCAN DISPLAY AND KEYPAD ONE CYCLE
; ENTRY: SI POINTED TO DISPLAY BUFFER
; EXIT: AH=KEY 0-35
;       AH=-1 NO KEY PRESSED

SCAN1    MOV BL,0
	MOV BH,1
	MOV AH,-1

	MOV CL,8

KCOL
	MOV AL,BH
	NOT AL

	
	OUT PORT1,AL ; WRITE DIGIT

       ; SEG CS      ; TEST READ FROM CODE SEGMENT
	MOV AL,[SI]  ; GET BUFFER
	
	OUT PORT2,AL ; WRTE SEGEMENT

	AND AL,7FH   ; MASK OFF DOT IF SET
	CMP AL,6
	JNZ SKIP10
	
	MOV CH,8      ; 30
	JMP DELAY1

SKIP10  MOV CH,16H    ; 100

DELAY1	DEC CH
	JNZ DELAY1

	
	MOV AL,0      ; TURN OFF LED
	OUT PORT2,AL


	MOV CH,5
DELAY3	DEC CH
	JNZ DELAY3


; NOW CHECK KEY PRESSED

	MOV CH,6
	
	MOV DX,PORT0
	IN AL,DX

KROW    RCR  AL,1
	JC NOKEY

	MOV AH,BL

NOKEY   INC BL
	DEC CH
	JNZ KROW

	ROL BH,1
	INC SI

	DEC CL
	JNZ KCOL 

; check serial port connection

        mov dx,port0

        IN al,dx	; CHECK received bit
	TEST al,80H   ; TEST RXD BIT
	JNZ no_serial      ; skip if no serial data

	mov ah,36     ; scan code for serial data
	
no_serial nop

	RET

; INITIALIZE USER REGISTER

INIT	MOV AX,0400H
	MOV [CURRENTAD],AX
	MOV [USER_IP],AX
	
	MOV AX,0
	MOV [USER_CS],AX
	MOV [USER_DS],AX
	MOV [USER_SS],AX
	MOV [USER_ES],AX
	
	MOV [COUNTER1],AL  ; CLEAR COUNTER1
	MOV AX,USER_STACK
	MOV [USER_SP],AX

	RET

; CONVERT AL TO 7-SEGMENT PATTERN
; ENTRY: AL
; EXIT: AL

NIBBLE2LED  MOV SI,CONVERT
            MOV AH,0
	    ADD SI,AX
            SEG CS
	    MOV AL,[SI]
	    RET

; CONVERT BYTE TO 7-SEGMENT AND PUT TO DATA FIELD
; ENTRY: AL

BYTE2LED    PUSH AX
            AND AL,0FH
	    CALL NIBBLE2LED
	    MOV [BUFFER],AL

	    POP AX
	    ROR AL,1
	    ROR AL,1
	    ROR AL,1
	    ROR AL,1

	    AND AL,0FH
	   
	    CALL NIBBLE2LED
	    MOV [BUFFER+1],AL
	    RET

; CONVERT WORD TO 7-SEGMENT AND PUT TO ADDRESS FIELD
; ENTRY: AX

WORD2LED   PUSH AX
	   PUSH AX
            AND AL,0FH
	    CALL NIBBLE2LED
	    MOV [BUFFER+3],AL

	    POP AX
	    ROR AL,1
	    ROR AL,1
	    ROR AL,1
	    ROR AL,1

	    AND AL,0FH
	   
	    CALL NIBBLE2LED
	    MOV [BUFFER+4],AL

            POP AX
	    MOV AL,AH

	    PUSH AX

	    AND AL,0FH
	    CALL NIBBLE2LED
	    MOV [BUFFER+5],AL

	    POP AX
	    ROR AL,1
	    ROR AL,1
	    ROR AL,1
	    ROR AL,1

	    AND AL,0FH
	   
	    CALL NIBBLE2LED
	    MOV [BUFFER+6],AL

	    RET

; CLEAR BUFFER TO BLANK DISPLAY

CLR_DISPLAY MOV SI,BUFFER
	    MOV CL,8
	    MOV AL,0
CLEAR	    MOV [SI],AL
	    INC SI
	    DEC CL
	    JNZ CLEAR
	    RET


; BEEP WHEN KEY PRESSED

BEEP        PUSH AX
	    MOV DX,PORT0
	    IN AL,DX
	    AND AL,40H
	    JZ NO_BEEP
	    
	    MOV BX,30
	    
BEEP1	    MOV AL,0CH
	    OUT PORT3,AL
	    CALL BUZZ_DELAY
	    MOV AL,4
	    OUT PORT3,AL
	    CALL BUZZ_DELAY

	    DEC BX
	    JNZ BEEP1

NO_BEEP
	    POP AX
	    RET
	 
BUZZ_DELAY  MOV CX,95h     ; FOR 523Hz rom beep

           ; mov cx,80h     ; test in ram beep
	    LOOP $
	    RET

;+++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++

SERVICE_BREAK

	    MOV [USER_AX],AX
	    MOV [USER_BX],BX
	    MOV [USER_CX],CX
	    MOV [USER_DX],DX
	    MOV [USER_BP],BP
	    MOV [USER_SI],SI
	    MOV [USER_DI],DI

	    POP AX 
	    MOV [USER_IP],AX
	    MOV [CURRENTAD],AX

	    POP AX
	    MOV [USER_CS],AX
	    POP AX
	    MOV [USER_FLAG],AX
	    MOV [USER_SP],SP
	  
	    CALL READ_MEMORY

	    MOV SP,[SAVE_SYSTEM_STACK]
	    
	    RET

; DISPLAY COLD BOOT MESSAGE 

SHOW_MSG    MOV CX,16
	    MOV SI,COLDMSG
	    MOV DI,BUFFER
SHOW1
	    SEG CS
	    MOV AL,[SI]
	    MOV [DI],AL
	    INC SI
	    INC DI

	    LOOP SHOW1


	    MOV CX,8
	    MOV SI,BUFFER+8

SHOW3	    PUSH CX
	   
	    MOV CX,20

SHOW2	    PUSH SI
	    PUSH CX
	    CALL SCAN1
	    POP CX
	    POP SI
	    LOOP SHOW2
	    
	    DEC SI

	    POP CX
	    LOOP SHOW3

	    RET


;********************** software UART 2400 bit/s **********************************

; SEND ASCII LETTER TO TERMINAL
; ENTRY: AL

COUT       push ax
           push cx
	   push dx

SEND_BYTE: mov dl,al
             
          mov al,0
          OUT PORT3,al
          CALL BIT_DELAY   ; SEND START BIT
         
          mov dh,8
            
CHK_BIT:  mov al,dl
	  and al,1
          jz SEND_ZERO
           
           mov al,4
           OUT port3,al
          JMP NEXT_BIT
             
SEND_ZERO: mov al,0
           OUT port3,al
           JMP NEXT_BIT
            
NEXT_BIT:  CALL BIT_DELAY
     
           
	   ror dl,1 
	   
           dec dh
           JNZ CHK_BIT
            
           mov al,4
          OUT PORT3,al
          CALL BIT_DELAY  ; SEND STOP BIT
	  
	  pop dx
	  pop cx
	  pop ax

          RET
           
; BIT PERIOD FOR 2400 BIT/S
            
BIT_DELAY   MOV CX,54h     ; found 1205Hz!  (1201x2=2402)
	    LOOP $
	    RET

; 1.5 bit delay

delay_1_5   MOV CX,7Eh     ; for 1.5 bit from start bit
	    LOOP $
	    RET

; RECEIVE BYTE FROM 2400 BIT/S TERMINAL
; EXIT: AL

cin        nop
GET_BYTE   mov dx,port0

CIN1	  IN al,dx	; CHECK START BIT
	  TEST al,80H   ; TEST RXD BIT
	  JNZ CIN1      ; REPEAT IF HIGH

	   CALL delay_1_5
	  
	
	   Mov bh,7
	  
	   Mov bl,0

            
CHK_BIT_RX IN al,dx
           AND AL,80H
	 ;  OUT 0,AL
	  
	   ADD AL,BL
	   MOV BL,AL
	   
	   ROR BL,1

	   CALL BIT_DELAY
                           	   
           Dec bh
      	   JNZ CHK_BIT_RX

	   CALL BIT_DELAY    ; CENTER OF STOP BIT
           
	   MOV Al,BL           ; RETURN BYTE TO A 
	  ; out 0,al

	   RET

 

; print hex
; entry: al

out1x:       push ax
	     and al,0fh
	     add al,"0"
	     cmp al,"9"
             jle out1x1     ; if al less than or equal 39h then print it
             add al,7       ; else add with 7

out1x1:	     call cout
	     pop ax
	     ret
	     
out2x:       push cx
             mov cl,4
             ror al,cl     ; rotate right four bits
	     call out1x
             rol al,cl     ; rotate left four bits
	     call out1x
             pop cx
	     ret

out4x:       push ax
             xchg ah,al
             call out2x
             pop ax
             call out2x
             ret


            
space:       mov al," "
	     call cout
	     ret

newline:    mov al,cr
	    call cout
	    mov al,lf
	    call cout
	    ret

; convert ASCII letter to one nibble 0-F
; 0-9 -> al-30
; A-F -> al-7
; entry: al
; exit: al

to_hex:  sub al,"0"
         cmp al,10
	 jl zero_nine
         and al,11011111b
	 sub al,7
zero_nine: ret
	
; read two ASCII bytes and convert them to one bye 8-bit data
; exit: al

get_hex: push cx
         push bx

         call get_byte
	 call to_hex
	 rol al,1
	 rol al,1
	 rol al,1
	 rol al,1
	 mov ah,al
	 call get_byte
	 call to_hex
	 add al,ah
	 
	 pop bx
	 pop cx

	 ret



; get Intel hex record and write to SRAM
;


get_record: call get_byte
            cmp al,esc
            jne is_colon?
            ret

is_colon?:  cmp al,":"
	    jne get_record	; wait until found begin of record

            xor al,al
            mov [bcs],al         ; clear byte check sum

	    mov cx,0		; clear counter 
	    call get_hex	; get number of byte
	    mov cl,al		; put to cl

            add [bcs],al

	    call get_hex	; get destination address, put to bx register
            mov bh,al           ; save high byte

            add [bcs],al


            call get_hex
            mov bl,al           ; and low byte

            add [bcs],al

	    call get_hex
            add [bcs],al

            cmp  al,1           ; end of record type is 01 ?
            jne  data_record    ; jump if not 01

wait_cr:    call get_byte
            cmp al,0dh
            jne wait_cr     ; until end of record sending! with lf detection


           ; mov  al,0ffh        ; finish loading turn debug led off
           ; mov  dx,p1ltch
            out  gpio1,al

            mov al,[bcs_error]
            cmp al,1
            jne no_error

            mov si,check_sum_error
            call pstr
            ret

no_error:   mov si,check_sum_ok
            call pstr
            ret

data_record: call get_hex       ; get data byte
            mov [bx],al         ; save to SRAM at ds:[bx]

            add [bcs],al

            inc bx              ; next location

            ;mov dx,port0       ; light debug led indicates loading is running
	    out gpio1,al

	    loop data_record    ; until cx = 0

            mov al,[bcs]
            neg al
            mov [bcs],al
            call get_hex        ; get check sum

            cmp al,[bcs]

            je  record_correct

            mov al,1
            mov [bcs_error],al    ; set byte check sum error flag

record_correct:

            jmp get_record	; back to next record



;***************************** TERMINAL SERVICE ROUTINES ***********************************
TERMINAL    pop ax    ; dummy pop

     
serial_command
       
         call get_command
         call download
	 call key_enter

; add the serial commands here, see example of Intel hex download key

;        call display_memory






          jmp serial_command


; key enter
key_enter mov al,[command]
          cmp al,13
	  jne exit_enter_key
	  mov si,title1
	  call pstr

exit_enter_key
	  call send_prompt
	  ret



get_command: call cin
             cmp al,20h
	     jb control_key
	     or al,20h    ; change to lower case letter
             
control_key
	     mov [command],al
             ret


; command execute
; get command from serial port

download: mov al,[command]
          cmp al,"l"
          jnz  exit_download

; load intel hex file

load:     mov si,load_hex
          call pstr

          mov al,0
          mov [bcs_error],al

          call get_record

exit_download

	  call send_prompt
          ret
         
pstr:    seg cs          ; override data segment for SI
         mov al,[si]
	 cmp al,eos
         jnz pstr1
	 ret

pstr1:
	 call cout
	 inc si
         jmp pstr

send_prompt: mov si,prompt
         call pstr
         ret




UNWANTED_INT:

         iret  


; LCD DRIVER HD44780

LCD_READY       push ax
                MOV DX,LCD+COMMAND_READ
WAIT	        IN AL,DX
		AND AL,80H
		JNE WAIT	; UNTIL READY
		pop ax
		RET

clear_lcd:  call lcd_ready
            MOV AL,1
	    MOV DX,LCD+COMMAND_WRITE
            OUT DX,AL
	    RET

init_lcd: call lcd_ready
          MOV DX,LCD+COMMAND_WRITE
	  MOV AL,38H
          OUT DX,AL
          
          call lcd_ready
	  MOV DX,LCD+COMMAND_WRITE
          MOV AL,0ch
          OUT DX,AL
          call clear_lcd

          ret

; print ASCII text on LCD
; entry: SI

put_str_lcd:  
           seg cs        ; need for rom placement
           MOV AL,[SI]
           CMP AL,0
	   JNE put_str_lcd1
           ret

put_str_lcd1:

          call lcd_ready
          MOV DX,LCD+DATA_WRITE
	  OUT DX,AL
	  INC SI
	  JMP put_str_lcd

; goto_xy set cursor location on lcd
; entry: BX: BH = x, BL = y

goto_xy:  call lcd_ready
          mov al,bl
          cmp al,0
          jne goto_xy1
          mov al,bh
          add al,80h
	  mov dx,lcd+command_write
          out dx,al
          ret

goto_xy1: cmp al,1
          jne goto_xy2
          mov al,bh
          add al,0c0h
	  mov dx,lcd+command_write
          out dx,al
          ret

goto_xy2: cmp al,2
          jne goto_xy3
          mov al,bh
          add al,094h
	  mov dx,lcd+command_write
          out dx,al
          ret

goto_xy3: cmp al,3
          jne goto_xy4
          mov al,bh
          add al,0d4h
	  mov dx,lcd+command_write
          out dx,al
          ret

goto_xy4: ret

; put_ch_lcd put character to lcd
; entry: AL

put_ch_lcd: call lcd_ready
            mov dx,lcd+data_write
	    out dx,al
            ret


TEST_LCD  CALL INIT_LCD
	  MOV SI,TEXT
	  CALL PUT_STR_LCD
	  mov bx,0001
	  call goto_xy
	  mov si,text2
	  call put_str_lcd
	  ret

TEXT      DFB "80C88 MICROPROCESSOR",0
text2     dfb "128kB RAM, 32kB ROM",0


;************** update test key with binary counting at gpio1 ****************

test_key ; call beep
         ; mov al,0ffh
	 ; out gpio1,al
	;  call test_lcd
	 ; mov al,0
	 ; out gpio1,al
        
	  MOV DX,LCD+COMMAND_READ
	  IN AL,DX
          AND AL,80H
	  JNE skip_lcd	; UNTIL READY
          
	  call test_lcd

skip_lcd
	MOV AX,service_timer
	MOV [03FCH],AX	; SERVICE ADDRESS FOR INT 3
	MOV AX,0F000H	; CS SEGMENT FOR MONTIOR ROM
	MOV [03FEH],AX
	sti
	jmp $


service_timer
	   mov al,[0]
	   inc al
	   mov [0],al
	   out 0,al
	   
skip	   iret



;********************** TEST CODE BEFORE ROM PROGRAMMING***************************

testuart   mov al,55h
           call cout
	   jmp testuart


testecho   call get_byte
           call cout
	   jmp testecho


UART	    MOV AL,0
	    OUT PORT3,AL
	    CALL UART_DELAY
	    MOV AL,4
	    OUT PORT3,AL
	    CALL UART_DELAY
	    JMP UART
	 
UART_DELAY  MOV CX,33h     ; FOR 523Hz 33h for 2
	    LOOP $
	    RET


TESTCODE    MOV AL,1
LOOP	    ROR AL,1
	    OUT GPIO1,AL
	    JMP LOOP

testcin     call get_byte
            jmp testcin


dump        mov cx,16
            
dump2	    push cx

             mov cx,16
             

dump1:       seg es
             mov al,[bx]
	     call out2x

             mov al,cl
             cmp al,16-7    ; backward couting!
             jne dump6
             mov al,"-"
             call cout
             jmp dump7

dump6:       call space

dump7:       inc bx
	     loop dump1

	     call newline

	     pop cx
	     
	     loop dump2 

	     ret


test_get_hex  call get_hex
	      out gpio1,al
	      jmp test_get_hex
















;*************************************** CONSTANTS ****************************************


; CONVERT HEX TO 7-SEGMENT PATTERN FOR 0-F

;convert  dfb 3fh,06h,5bh,4fh,66h,6dh,7dh,07h,7fh,6fh,77h,7ch,39h,5eh,79h,71h

CONVERT   DFB 03FH   ; '0'
	  DFB 006H   ; '1'
	  DFB 05BH   ; '2'	
	  DFB 04FH
	  DFB 066H
	  DFB 06DH
	  DFB 07DH
	  DFB 007H
	  DFB 07FH
	  DFB 06FH
	  DFB 077H
	  DFB 07CH
	  DFB 039H
	  DFB 05EH
	  DFB 079H
	  DFB 071H   ; 'F'

; COLD BOOT MESSAGE

COLDMSG   DFB 0   
	  DFB 0   
	  DFB 0   	
	  DFB 07FH
	  DFB 07FH
	  DFB 03FH
	  DFB 07FH
	  DFB 0
	  DFB 0
	  DFB 0
	  DFB 0
	  DFB 0
	  DFB 0
	  DFB 0
	  DFB 0
	  DFB 0   


; Key-posistion-code to key-internal-code conversion table.

KEYTAB:
K0	DFB 10H	 ; IP
K1	DFB 11H  ; REG
K2	DFB 12H	 ; DATA
K3	DFB 13H  ; ADDR
K4	DFB 0FFH ; N/A
K5	DFB 0FFH ; N/A
K6	DFB 0FH  ; F
K7      DFB 0BH  ; B
K8      DFB 7    ; 7
K9      DFB 3    ; 3
K10     DFB 0FFH ; N/A
K11     DFB 0FFH ; N/A
K12     DFB 0EH  ; KEY E
K13     DFB 0AH  ; KEY A
K14     DFB 6    ; KEY 6
K15     DFB 2    ; KEY 2
K16     DFB 20H  ; KEY +
K17     DFB 21H  ; KEY GO
K18     DFB 0DH  ; KEY D
K19     DFB 9    ; KEY 9
K20     DFB 5    ; KEY 5
K21     DFB 1    ; KEY 1
K22     DFB 19H  ; KEY -
K23     DFB 22H  ; KEY STEP
K24     DFB 0CH  ; KEY C
K25     DFB 8    ; KEY 8
K26     DFB 4    ; KEY 4
K27     DFB 0    ; KEY 0
K28     DFB 1AH  ; CBR
K29     DFB 23H  ; KEY DEL
K30     DFB  14H ; KEY COPY
K31     DFB  15H ; KEY REL
K32     DFB  16H  ; KEY SEND
K33     DFB  17H  ; KEY LOAD
K34     DFB  18H  ; KEY SBR
K35     DFB  24H  ; KEY INS 
K36     DFB  40h  ; RXD code 




; string constants

title1:         dfb cr,lf,lf,"8088 MICROPROCESSOR KIT (C) 2016",eos
prompt:		dfb cr,lf,lf,">",eos
load_hex:	dfb "load Intel hex file...",cr,lf,eos
check_sum_error: dfb cr,lf,"checksum errors!",eos
check_sum_ok:   dfb cr,lf,"no errors",eos



;****** utilities subroutines that may called from very far location, must return with retf instruction *** 
	org 0D000H

scan_display call scan1
	     retf

beep_far     call beep
             retf

cout_far     call cout  ; send AL to UART 2400 bit/s
             retf

cin_far      call cin
             retf

byte2led_far call byte2led
             retf

word2led_far call word2led
             retf

init_lcd_far call init_lcd
             retf

put_ch_lcd_far call put_ch_lcd
               retf


;***************************reset vector FFFF0 *******************************
           org 0FFF0h
          
	 JMP  FAR PTR start,0F000H ; jump to start
	 



	  
	   end

