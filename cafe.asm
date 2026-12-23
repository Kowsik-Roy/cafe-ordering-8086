; CSE341 | Assembly Cafe - ordering and billing
; 8086, DOS INT 21h, small memory model
; Menu selections are single keys. End feedback and tip percentages with Enter.

.MODEL SMALL
.STACK 100h

.DATA
    MAX_LINES           EQU 20
    ; Menu IDs are 1-based. Index this table with ID - 1.
    prices              DB 35, 50, 40, 20, 35, 45, 30, 25

    ; --- Strings for Display ---
    welcome_msg         DB 'Welcome to the Assembly Cafe!$'
    menu_header         DB 13, 10, '--- Our Menu ---$'
    menu_item_1_str     DB 13, 10, '1. Coffee.......Tk 35$'
    menu_item_2_str     DB 13, 10, '2. Sandwich.....Tk 50$'
    menu_item_3_str     DB 13, 10, '3. Cake.........Tk 40$'
    menu_item_4_str     DB 13, 10, '4. Tea..........Tk 20$'
    menu_item_5_str     DB 13, 10, '5. Iced Tea.....Tk 35$'
    menu_item_6_str     DB 13, 10, '6. Cold Coffee..Tk 45$'
    menu_item_7_str     DB 13, 10, '7. Espresso.....Tk 30$'
    menu_item_8_str     DB 13, 10, '8. Juice........Tk 25$'
    prompt_item         DB 13, 10, 13, 10, 'Enter item number (1-8): $'
    prompt_quantity     DB 13, 10, 'Enter quantity (1-9): $'
    prompt_another      DB 13, 10, 'Add another item? (y/n): $'
    total_bill_str      DB 13, 10, 'Subtotal: Tk $'
    thank_you_msg       DB 13, 10, 'Thank you for your order!$'
    prompt_rate_header  DB 13, 10, 13, 10, 'Would you like to rate your items? (y/n): $'
    prompt_rate_item    DB 13, 10, 'Rate item number $'
    rating_prompt_end   DB ' (1-5 stars): $'
    rating_received_msg DB 13, 10, 'Rating received: $'
    prompt_feedback_q   DB 13, 10, 'Would you like to leave feedback? (y/n): $'
    prompt_feedback_msg DB 13, 10, 'Please type your feedback (max 200 chars, then Enter): $'
    feedback_received   DB 13, 10, 'Thank you for your feedback! It was: $'
    reset_prompt        DB 13, 10, 'Place another order? (y/n): $'
    invalid_input_msg   DB 13, 10, 'Invalid input. Please try again!$'
    limit_msg           DB 13, 10, 'Order limit reached (20 lines). Proceeding to billing.$'
    tip_msg             DB 13, 10, 'Do you want to tip? (y/n): $'
    tip_msg_amount      DB 13, 10, 'Tip percentage (1-50, then Enter): $'
    thanks_tip_msg      DB 13, 10, 'Tip: Tk $'
    final_bill_msg      DB 13, 10, 'Total due: Tk $'
    newline             DB 13, 10, '$'

    ; Each line has a menu ID, quantity and optional rating.
    ordered_items       DB MAX_LINES DUP(?)
    ordered_quantities  DB MAX_LINES DUP(?)
    ordered_ratings     DB MAX_LINES DUP(?)
    order_count         DB 0
    total_bill          DW 0
    current_item        DB ?
    current_quantity    DB ?
    tip                 DW 0
    tip_paisa           DW 0

    ; DOS 0Ah buffers include one byte of capacity for the final CR.
    feedback_buffer_len DB 201
    feedback_actual_len DB 0
    feedback_text       DB 201 DUP(?)
    ; Keep a third digit so overlong percentages can be rejected.
    tip_buffer_len      DB 4
    tip_actual_len      DB 0
    tip_text            DB 4 DUP(?)

.CODE
MAIN PROC
    ; Initialize data segment
    MOV AX, @DATA
    MOV DS, AX

main_loop:
    ; Reset program state for a new order
    MOV AX, 0
    MOV order_count, AL
    MOV total_bill, AX

    ; 1. Display Welcome Screen & Menu
    CALL display_menu

order_loop:
    CALL get_item_number
    MOV current_item, AL
    CALL get_quantity
    MOV current_quantity, AL
    CALL store_order

    ; Stop here before a 21st write can reach the next array.
    CMP order_count, MAX_LINES
    JAE order_full
    LEA DX, prompt_another
    CALL ask_yes_no
    CMP AL, 'y'
    JE order_loop
    JMP billing

order_full:
    LEA DX, limit_msg
    CALL print_string

billing:
    CALL calculate_bill_proc
    LEA DX, total_bill_str
    CALL print_string
    MOV AX, total_bill
    CALL print_decimal
    CALL get_ratings
    CALL get_feedback
    CALL give_tip

    LEA DX, reset_prompt
    CALL ask_yes_no
    LEA DX, newline
    CALL print_string
    CMP AL, 'y'
    JE main_loop

    ; Exit the program
    MOV AX, 4C00h
    INT 21h

MAIN ENDP

; --- PROCEDURES ---

display_menu PROC
    PUSH AX
    PUSH DX

    LEA DX, welcome_msg
    CALL print_string

    LEA DX, menu_header
    CALL print_string

    LEA DX, menu_item_1_str
    CALL print_string

    LEA DX, menu_item_2_str
    CALL print_string

    LEA DX, menu_item_3_str
    CALL print_string

    LEA DX, menu_item_4_str
    CALL print_string

    LEA DX, menu_item_5_str
    CALL print_string

    LEA DX, menu_item_6_str
    CALL print_string

    LEA DX, menu_item_7_str
    CALL print_string

    LEA DX, menu_item_8_str
    CALL print_string

    POP DX
    POP AX
    RET
display_menu ENDP

; DX points to a prompt. Return lowercase 'y' or 'n' in AL.
ask_yes_no PROC
    PUSH BX
    MOV BX, DX
yes_no_input:
    MOV DX, BX
    CALL print_string
    MOV AH, 1
    INT 21h
    OR AL, 20h
    CMP AL, 'y'
    JE yes_no_done
    CMP AL, 'n'
    JE yes_no_done
    LEA DX, invalid_input_msg
    CALL print_string
    JMP yes_no_input
yes_no_done:
    POP BX
    RET
ask_yes_no ENDP

get_item_number PROC
    PUSH DX

item_input:
    LEA DX, prompt_item
    CALL print_string

    MOV AH, 1           ; Single character input
    INT 21h

    ; Check if input is a digit
    CMP AL, '1'
    JL invalid_item
    CMP AL, '8'
    JG invalid_item

    SUB AL, '0'         ; Convert ASCII to number
    JMP item_exit

invalid_item:
    LEA DX, invalid_input_msg
    CALL print_string
    JMP item_input
item_exit:
    POP DX
    RET
get_item_number ENDP

get_quantity PROC
    PUSH DX

quantity_input:
    LEA DX, prompt_quantity
    CALL print_string

    MOV AH, 1           ; Single character input
    INT 21h

    ; Check if input is a digit between 1-9
    CMP AL, '1'
    JL invalid_quantity
    CMP AL, '9'
    JG invalid_quantity

    SUB AL, '0'         ; Convert ASCII to number
    JMP quantity_exit

invalid_quantity:

    LEA DX, invalid_input_msg
    CALL print_string
    JMP quantity_input

quantity_exit:
    POP DX
    RET
get_quantity ENDP

store_order PROC
    PUSH AX
    PUSH BX
    PUSH SI

    ; Get current order count
    MOV BL, order_count
    MOV BH, 0
    MOV SI, BX

    ; Store item number
    MOV AL, current_item
    MOV ordered_items[SI], AL

    ; Store quantity
    MOV AL, current_quantity
    MOV ordered_quantities[SI], AL

    ; Initialize rating to 0
    MOV ordered_ratings[SI], 0

    ; Increment order count
    INC order_count

    POP SI
    POP BX
    POP AX
    RET
store_order ENDP

; Maximum subtotal = 20 lines * 9 units * Tk 50 = Tk 9000.
calculate_bill_proc PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH SI
    XOR AX, AX
    MOV total_bill, AX
    XOR CX, CX
    MOV CL, order_count
    JCXZ calc_exit
    XOR SI, SI
    XOR BX, BX
calc_loop:
    MOV BL, ordered_items[SI]
    DEC BX
    MOV AL, ordered_quantities[SI]
    MUL prices[BX]
    ADD total_bill, AX
    INC SI
    LOOP calc_loop
calc_exit:
    POP SI
    POP CX
    POP BX
    POP AX
    RET
calculate_bill_proc ENDP

get_ratings PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
    LEA DX, prompt_rate_header
    CALL ask_yes_no
    CMP AL, 'y'
    JE do_ratings
    JMP ratings_exit

do_ratings:
    MOV CL, order_count
    MOV CH, 0

    MOV SI, 0

ratings_loop:
    ; Display item number prompt
    LEA DX, prompt_rate_item
    CALL print_string

    MOV DL, ordered_items[SI]
    ADD DL, '0'
    MOV AH, 2
    INT 21h

    LEA DX, rating_prompt_end
    CALL print_string

    ; Get rating
    MOV AH, 1
    INT 21h

    ; Validate rating (1-5)
    CMP AL, '1'
    JL invalid_rating
    CMP AL, '5'
    JG invalid_rating

    SUB AL, '0'         ; Convert ASCII to number
    JMP store_rating

invalid_rating:
    LEA DX, invalid_input_msg
    CALL print_string
    JMP ratings_loop    ; Try again for same item

store_rating:
    MOV ordered_ratings[SI], AL

    INC SI              ; Move to next item
    LOOP ratings_loop

    ; Display all ratings
    LEA DX, rating_received_msg
    CALL print_string
    LEA DX, newline
    CALL print_string

    MOV CL, order_count

    MOV SI, 0          ; Start with first item

print_ratings_loop:
    ; Item number
    MOV DL, ordered_items[SI]
    ADD DL, '0'
    MOV AH, 2
    INT 21h

    ; Colon separator
    MOV DL, ':'
    INT 21h

    ; Rating
    MOV DL, ordered_ratings[SI]
    ADD DL, '0'
    INT 21h

    ; Newline
    LEA DX, newline
    CALL print_string

    INC SI
    LOOP print_ratings_loop

ratings_exit:
    POP SI
    POP DX
    POP CX
    POP BX
    POP AX
    RET
get_ratings ENDP

get_feedback PROC
    PUSH AX
    PUSH CX
    PUSH DX
    PUSH SI
    LEA DX, thank_you_msg
    CALL print_string
    LEA DX, prompt_feedback_q
    CALL ask_yes_no
    CMP AL, 'n'
    JE feedback_exit

    LEA DX, prompt_feedback_msg
    CALL print_string
    MOV feedback_actual_len, 0
    LEA DX, feedback_buffer_len
    MOV AH, 0Ah
    INT 21h

    ; Print exactly the returned count. User text can contain '$'.
    LEA DX, feedback_received
    CALL print_string
    XOR CX, CX
    MOV CL, feedback_actual_len
    JCXZ feedback_exit
    XOR SI, SI
feedback_loop:
    MOV DL, feedback_text[SI]
    MOV AH, 2
    INT 21h
    INC SI
    LOOP feedback_loop
feedback_exit:
    POP SI
    POP DX
    POP CX
    POP AX
    RET
get_feedback ENDP

; Read one or two decimal digits and return a percentage in AX.
read_percentage PROC
    PUSH BX
    PUSH CX
    PUSH DX
    PUSH SI
percent_input:
    LEA DX, tip_msg_amount
    CALL print_string
    MOV tip_actual_len, 0
    LEA DX, tip_buffer_len
    MOV AH, 0Ah
    INT 21h
    XOR CX, CX
    MOV CL, tip_actual_len
    JCXZ percent_invalid
    CMP CL, 2
    JA percent_invalid
    XOR SI, SI
    XOR AX, AX
    MOV BL, 10
percent_digit:
    MOV DL, tip_text[SI]
    SUB DL, '0'
    CMP DL, 9
    JA percent_invalid
    MUL BL
    ADD AL, DL
    INC SI
    LOOP percent_digit
    CMP AX, 1
    JB percent_invalid
    CMP AX, 50
    JBE percent_ready
percent_invalid:
    LEA DX, invalid_input_msg
    CALL print_string
    JMP percent_input
percent_ready:
    POP SI
    POP DX
    POP CX
    POP BX
    RET
read_percentage ENDP

give_tip PROC
    PUSH AX
    PUSH BX
    PUSH DX
    MOV tip, 0
    MOV tip_paisa, 0
    LEA DX, tip_msg
    CALL ask_yes_no
    CMP AL, 'n'
    JE show_total
    CALL read_percentage

    ; Keep the full product in DX:AX. 9000 * 50 exceeds 16 bits.
    MUL total_bill
    MOV BX, 100
    DIV BX
    MOV tip, AX
    MOV tip_paisa, DX
    LEA DX, thanks_tip_msg
    CALL print_string
    MOV AX, tip
    CALL print_amount
show_total:
    LEA DX, final_bill_msg
    CALL print_string
    MOV AX, total_bill
    ADD AX, tip
    CALL print_amount
    POP DX
    POP BX
    POP AX
    RET
give_tip ENDP

; All menu prices are whole taka, so the fractional part comes from the tip.
; Print AX in taka followed by the two digits of tip_paisa.
print_amount PROC
    PUSH AX
    PUSH DX
    CALL print_decimal
    MOV DL, '.'
    MOV AH, 2
    INT 21h
    CMP tip_paisa, 10
    JAE print_fraction
    MOV DL, '0'
    MOV AH, 2
    INT 21h
print_fraction:
    MOV AX, tip_paisa
    CALL print_decimal
    POP DX
    POP AX
    RET
print_amount ENDP

; Utility Procedures

print_string PROC
    PUSH AX
    MOV AH, 9
    INT 21h
    POP AX
    RET
print_string ENDP

print_decimal PROC
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX

    ; Handle zero case
    CMP AX, 0
    JNE convert
    MOV DL, '0'
    MOV AH, 2
    INT 21h
    JMP print_done

convert:
    MOV BX, 10          ; Divisor
    MOV CX, 0          ; Digit counter

divide_loop:
    XOR DX, DX          ; Clear upper word of dividend
    DIV BX              ; AX = quotient, DX = remainder
    PUSH DX             ; Save digit
    INC CX              ; Count digits
    CMP AX, 0        ; Check if quotient is zero
    JNE divide_loop     ; If not, continue

print_loop:
    POP DX              ; Get digit
    ADD DL, '0'         ; Convert to ASCII
    MOV AH, 2           ; Display character
    INT 21h
    LOOP print_loop

print_done:
    POP DX
    POP CX
    POP BX
    POP AX
    RET
print_decimal ENDP

END MAIN
