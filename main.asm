
.data

FileDir: .asciiz "programa1.txt" 
.align 2

# Buff para um caractere
FileBuffer: .space 4

# Vetor com ate 64 inst de 4 bytes
programa: .space 256

# Vetor para armazenar o numero de instrucoes
num_instrucoes: .word 0

# Vetor para simular a RAM posteriormente
memoria: .space 1024

# Vetor para simular os registradores (32 words, R[k] = k*4)
registradores: .space 128

# Variaveis que guardam o endereco da proxima instrucao e a palavra de 32 bits do ciclo atual
PC_simulado: .word 0
IR_simulado: .word 0

	
	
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

    sw $s3, num_instrucoes # salva total de instrucoes lidas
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

    # executa simulacao apenas se leitura do arquivo teve sucesso
    bne $s5, $zero, end
    jal reset_maquina
    jal executar_programa

end:

    li $v0, 10
    syscall

reset_maquina:
	#loop de 32 words para zerar os registradores
	#loop de 256 words para zerar a memoria
	#zera PC_simulado e IR_simulado
	#copia ~programa~ para o inicio de ~memoria~  
	
	li $t0, 0 #controle pro loop inicial
	la $t1, registradores #carrega endereco inicial do vetor

	inicio_loop_reg:	
		beq $t0, 128, fim_loop_reg #loop para zerar os 32words de registradores

		addu $t2, $t1, $t0 #endereco = base + offset
		sw $zero, 0($t2) #salvo 0 no deslocamento exato(em t2)
	
		addi $t0, $t0, 4
		j inicio_loop_reg

	fim_loop_reg:

	move $t0, $zero	
	la $t1, memoria
	
	inicio_loop_mem:	

		beq $t0, 1024, fim_loop_mem

		addu $t2, $t1, $t0
		sw $zero, 0($t2)

		addi $t0, $t0, 4
		j inicio_loop_mem

	fim_loop_mem:

	la $t0, PC_simulado
	sw $zero, 0($t0)

	la $t0, IR_simulado
	sw $zero, 0($t0)

	move $t0, $zero
	lw $t1, num_instrucoes
	sll $t1, $t1, 2 #convertendo o N de instrucoes p bytes pra ser o limite do loop
	la $t2, programa
	la $t3, memoria
	
	inicio_loop_copia:
		beq $t0, $t1, fim_loop_copia

		#carrego a palavra em base_programa + offset
		addu $t4, $t2, $t0
		lw $t5, 0($t4)

		#gravo a palavra em base_memoria + offset
		addu $t4, $t3, $t0
		sw $t5, 0($t4)

		addi $t0, $t0, 4
	
		j inicio_loop_copia
	fim_loop_copia:	
	
	jr $ra


ler_reg:
	#leio entrada a0 = indice do registrador(0..31)
	#a saida v0 e o valor 32bits em R[$a0]
	sll $t0, $a0, 2
	la $t1, registradores
	addu $t0, $t0, $t1
	lw $v0, 0($t0)
	jr $ra

escrever_reg:
	#leio o numero do registrador a0(0..31)
	#leio o valor a gravar em a1

	beq $a0, $zero, escrever_reg_fim #verifica se a0 = 0, se sim, nao escreve
	sll $t0, $a0, 2 #converte em bytes

	la $t1, registradores
	addu $t1, $t1, $t0 #carrego endereco base + offset = local exato para escrever o valor no registrador

	sw $a1, 0($t1) #escrevo o valor no registrador em si

	escrever_reg_fim:	
	jr $ra

ler_palavra:
	#leio entrada a0 = endereco em bytes, a1 = tipo (0 = FETCH, 1 = LW)
	#saida v0 = palavra lida, v1 = status (0 = ok, 1 = desalinhado, 2 = fora da faixa)

	#verifica alinhamento (multiplo de 4 -> 2 ultimos bits tem que ser 0)
	andi $t0, $a0, 3
	bne $t0, $zero, ler_palavra_erro_alinhamento

	#se a1 != 0, checa faixa de dados (LW)
	bne $a1, $zero, ler_palavra_check_lw

	#faixa FETCH: 0 <= a0 < num_instrucoes * 4
	slt $t0, $a0, $zero
	bne $t0, $zero, ler_palavra_erro_faixa

	lw $t1, num_instrucoes
	sll $t1, $t1, 2 #limite em bytes do programa
	slt $t0, $a0, $t1
	beq $t0, $zero, ler_palavra_erro_faixa

	j ler_palavra_ok

	ler_palavra_check_lw:
	#faixa LW (dados): 256 <= a0 <= 1020
	slti $t0, $a0, 256
	bne $t0, $zero, ler_palavra_erro_faixa

	slti $t0, $a0, 1024
	beq $t0, $zero, ler_palavra_erro_faixa

	ler_palavra_ok:
	la $t1, memoria
	addu $t1, $t1, $a0 #carrega endereco base + offset na memoria simulada
	lw $v0, 0($t1)
	move $v1, $zero #status ok
	jr $ra

	ler_palavra_erro_alinhamento:
	move $v0, $zero
	li $v1, 1 #erro de alinhamento
	jr $ra

	ler_palavra_erro_faixa:
	move $v0, $zero
	li $v1, 2 #erro de endereco fora da faixa
	jr $ra

escrever_palavra:
	#leio entrada a0 = endereco em bytes, a1 = valor 32bits a gravar
	#saida v1 = status (0 = ok, 1 = desalinhado, 2 = fora da faixa)

	#verifica alinhamento (multiplo de 4 -> 2 ultimos bits tem que ser 0)
	andi $t0, $a0, 3
	bne $t0, $zero, escrever_palavra_erro_alinhamento

	#faixa SW (dados): 256 <= a0 <= 1020
	slti $t0, $a0, 256
	bne $t0, $zero, escrever_palavra_erro_faixa

	slti $t0, $a0, 1024
	beq $t0, $zero, escrever_palavra_erro_faixa

	la $t1, memoria
	addu $t1, $t1, $a0 #carrega endereco base + offset na memoria simulada
	sw $a1, 0($t1) #grava valor na memoria simulada
	move $v1, $zero #status ok
	jr $ra

	escrever_palavra_erro_alinhamento:
	li $v1, 1 #erro de alinhamento
	jr $ra

	escrever_palavra_erro_faixa:
	li $v1, 2 #erro de endereco fora da faixa
	jr $ra

executar_programa:
	#ciclo Fetch-Decode-Execute das instrucoes carregadas em memoria
	#saida v0 = status (0 = ok, 1 = erro fetch, 2 = inst invalida, 3 = erro lw, 4 = erro sw)

	#prologo: salva $ra e $s0..$s5 na pilha
	addi $sp, $sp, -28
	sw $ra, 24($sp)
	sw $s0, 20($sp)
	sw $s1, 16($sp)
	sw $s2, 12($sp)
	sw $s3, 8($sp)
	sw $s4, 4($sp)
	sw $s5, 0($sp)

	#calcula limite em bytes do programa (num_instrucoes * 4)
	lw $s0, num_instrucoes
	sll $s0, $s0, 2

	exec_loop:
		lw $t0, PC_simulado
		slt $t1, $t0, $s0
		beq $t1, $zero, exec_ok #se PC >= limite, terminou o programa

		#1. FETCH: busca instrucao no endereco PC_simulado via ler_palavra
		move $a0, $t0
		li $a1, 0 #tipo 0 = FETCH
		jal ler_palavra
		bne $v1, $zero, exec_erro_fetch

		#grava instrucao buscada em IR_simulado
		la $t0, IR_simulado
		sw $v0, 0($t0)

		#2. PC <- PC + 4
		la $t0, PC_simulado
		lw $t1, 0($t0)
		addi $t1, $t1, 4
		sw $t1, 0($t0)

		#3. DECODE: extrai campos de IR_simulado
		lw $t0, IR_simulado

		#opcode (bits 31..26)
		srl $t1, $t0, 26

		#rs (bits 25..21)
		srl $s1, $t0, 21
		andi $s1, $s1, 31

		#rt (bits 20..16)
		srl $s2, $t0, 16
		andi $s2, $s2, 31

		#rd (bits 15..11)
		srl $s3, $t0, 11
		andi $s3, $s3, 31

		#funct (bits 5..0)
		andi $t2, $t0, 63

		#imediato 16 bits com extensao de sinal para 32 bits
		sll $s4, $t0, 16
		sra $s4, $s4, 16

		#4. EXECUTE: despacho pelo opcode
		beq $t1, $zero, exec_add #opcode 000000 (formato R)

		li $t3, 8
		beq $t1, $t3, exec_addi #opcode 001000 (ADDI)

		li $t3, 35
		beq $t1, $t3, exec_lw #opcode 100011 (LW)

		li $t3, 43
		beq $t1, $t3, exec_sw #opcode 101011 (SW)

		j exec_erro_inst #opcode invalido

	exec_add:
		#confirma funct == 32 (100000 = ADD)
		li $t3, 32
		bne $t2, $t3, exec_erro_inst

		#le R[rs] e preserva em $s5
		move $a0, $s1
		jal ler_reg
		move $s5, $v0

		#le R[rt]
		move $a0, $s2
		jal ler_reg

		#R[rd] <- R[rs] + R[rt] (addu evita trap de overflow)
		addu $a1, $s5, $v0
		move $a0, $s3
		jal escrever_reg
		j exec_loop

	exec_addi:
		#le R[rs]
		move $a0, $s1
		jal ler_reg

		#R[rt] <- R[rs] + signext(imm)
		addu $a1, $v0, $s4
		move $a0, $s2
		jal escrever_reg
		j exec_loop

	exec_lw:
		#le R[rs] e calcula endereco efetivo R[rs] + signext(imm)
		move $a0, $s1
		jal ler_reg
		addu $a0, $v0, $s4

		#le palavra da memoria simulada (tipo 1 = LW)
		li $a1, 1
		jal ler_palavra
		bne $v1, $zero, exec_erro_lw

		#R[rt] <- palavra lida
		move $a0, $s2
		move $a1, $v0
		jal escrever_reg
		j exec_loop

	exec_sw:
		#le R[rs] e guarda endereco efetivo em $s5
		move $a0, $s1
		jal ler_reg
		addu $s5, $v0, $s4

		#le R[rt] (valor a gravar)
		move $a0, $s2
		jal ler_reg

		#Mem32[addr] <- R[rt]
		move $a0, $s5
		move $a1, $v0
		jal escrever_palavra
		bne $v1, $zero, exec_erro_sw
		j exec_loop

	exec_ok:
		move $v0, $zero
		j exec_fim

	exec_erro_fetch:
		li $v0, 1
		j exec_fim

	exec_erro_inst:
		li $v0, 2
		j exec_fim

	exec_erro_lw:
		li $v0, 3
		j exec_fim

	exec_erro_sw:
		li $v0, 4

	exec_fim:
		#epilogo: restaura $s0..$s5 e $ra da pilha
		lw $s5, 0($sp)
		lw $s4, 4($sp)
		lw $s3, 8($sp)
		lw $s2, 12($sp)
		lw $s1, 16($sp)
		lw $s0, 20($sp)
		lw $ra, 24($sp)
		addi $sp, $sp, 28
		jr $ra


