
.data

FileDir: .asciiz "programa1.txt" 
.align 2

# Buff para um caractere
FileBuffer: .space 4

# Vetor com ate 64 inst de 4 bytes
programa: .space 256

## Anotações
# s1 <- tamanho da instrução em leitura
# s2 <- buffer temporário de instrução em leitura
# s3 <- contador de instruções lidas
# s4 <- maximo de instruções permitidas
# s0 <- pointer do arquivo 


.text

main:

    # init
    li $s1, 0      # isnt size counter
    li $s2, 0      # inst buff
    li $s3, 0      # inst counter
    li $s4, 64     # max

    # open file
    li $v0, 13
    la $a0, FileDir
    li $a1, 0   # read
    syscall

    # sanity check
    slt $t0, $v0, $zero
    bne $t0, $zero, open_error

    move $s0, $v0        # carregar desc do arquivo em s0

    la $t1, FileBuffer # carregar endereço do buff em t1

read_loop:

    # clean buff
    sw $zero, 0($t1)

    # read char into buff
    li $v0, 14
    move $a0, $s0
    move $a1, $t1
    li $a2, 1
    syscall

    # sanity
    slti $t0, $v0, 0
    bne $t0, 0, read_error
    
    beq $v0, $zero, end_file # EOF check

    # read buff onto t2
    lw $t2, 0($t1)

    # \n
    li $t3, 10
    beq $t2, $t3, finish_line

    # \r
    li $t3, 13
    beq $t2, $t3, finish_line

    # 0
    li $t3, 48
    beq $t2, $t3, bit_zero

    # 1
    li $t3, 49
    beq $t2, $t3, bit_one

    # else
    j invalid_char


bit_zero:

    sll $s2, $s2, 1 # append 0

    addi $s1, $s1, 1 # inc counter

    j read_loop


bit_one:


    sll $s2, $s2, 1 # append 0

    li $t3, 1
    or $s2, $s2, $t3 # set new to 1

    addi $s1, $s1, 1 # inc counter

    j read_loop


finish_line:

    # empty line sanity check 
    beq $s1, $zero, read_loop

    # 32 bit sanity check
    li $t3, 32
    bne $s1, $t3, invalid_line

    # ins count space sanity check
    slt $t0, $s3, $s4
    beq $t0, $zero, too_many

    # save new inst
    la $t2, programa
    sll $t3, $s3, 2
    addu $t2, $t2, $t3
    sw $s2, 0($t2)
    addi $s3, $s3, 1 #inc inst counter

    # reset counter and inst buff
    move $s1, $zero
    move $s2, $zero

    j read_loop


 end_file:

    beq $s1, $zero, check_program # empty sanity

    li $t0, 32
    bne $s1, $t0, invalid_line # inst size sanity

    # inst count sanity chk
    slt $t0, $s3, $s4
    beq $t0, $zero, too_many

    # save last inst
    la $t2, programa
    sll $t3, $s3, 2
    addu $t2, $t2, $t3
    sw $s2, 0($t2) 
    
    addi $s3, $s3, 1 #inc inst count

check_program:

    # empty program sanity check
    beq $s3, $zero, empty_program

    move $s5, $zero # success
    j close_file


open_error:
    li $s5, 1
    j end

read_error:
    li $s5, 2
    j close_file

invalid_line:
    li $s5, 3
    j close_file

invalid_char:
    li $s5, 4
    j close_file

too_many:
    li $s5, 5
    j close_file

empty_program:
    li $s5, 6
    j close_file


close_file:

    li $v0, 16
    move $a0, $s0
    syscall

print_result:

    # Sucesso: imprime quantidade de instrucoes
    beq $s5, $zero, print_count

    # Erro: imprime codigo negativo
    sub $a0, $zero, $s5
    
    li $v0, 1
    syscall

print_count:

    move $a0, $s3

end:

    li $v0, 10
    syscall
