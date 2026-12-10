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

# ======================= CACHE (UM UNICO VETOR) =======================
# Layout logico, definido pelo codigo (144 bytes):
#   bytes   0..127 : 8 linhas de 16 bytes. Linha k comeca em 16*k:
#                      +0 valid | +4 tag | +8 palavra0 | +12 palavra1
#   bytes 128..143 : LRU por linha (so two-way): lru[set] = col a substituir
# Direto  : linha = INDEX (0..7)         -> 1 col por linha
# Two-way : linha = SET*2 + VIA (0..7)   -> 2 cols por linha
.align 2
cache: .space 127
lru_pile: .space 16 # 4 elementos de 4bytes cada

# Parametros
cache_modo:     .word 0   # 0 = direto, 1 = two-way
cache_cols:     .word 1   # cols por linha
idx_mask: .word 7   # mascara de idx aplicada ao numero do bloco
tag_size: .word 3   # tag = bloco >> bits

# Estatisticas: para tipo k (0 FETCH, 1 LW, 2 SW): hits em 8*k, misses em 8*k+4
#   bytes 24 = substituicoes de linhas validas | bytes 28 = contador de acessos
stats: .space 32

# Ultimo acesso (para o rastreamento)
trace_ativo: .word 1
ac_seq:   .word 0
ac_tipo:  .word 0
ac_addr:  .word 0
ac_bloco: .word 0
ac_idx:   .word 0
ac_tag:   .word 0
ac_hit:   .word 0
ac_subst: .word 0

# Textos (por ultimo, para nao desalinhar as words acima)
s_tipos: .asciiz " FETCH "     # 8 bytes cada: indexado por tipo*8
         .asciiz " LW    "
         .asciiz " SW    "
s_hash:  .asciiz "#"
s_end:   .asciiz " end="
s_bloco: .asciiz " bloco="
s_tag:   .asciiz " tag="
s_idx:   .asciiz " idx/set="
s_off:   .asciiz " off="
s_hit:   .asciiz "  HIT"
s_miss:  .asciiz "  MISS"
s_subst: .asciiz " +SUBSTITUICAO"
s_nl:    .asciiz "\n"
s_dir:   .asciiz "\n===== CACHE MAPEAMENTO DIRETO =====\n"
s_two:   .asciiz "\n===== CACHE TWO-WAY (LRU) =====\n"
s_glob:  .asciiz "-- Global --\n"
s_f:     .asciiz "-- FETCH --\n"
s_l:     .asciiz "-- LW --\n"
s_s:     .asciiz "-- SW --\n"
s_acc:   .asciiz "Acessos: "
s_hits:  .asciiz "  HITs: "
s_miss2: .asciiz "  MISSes: "
s_th:    .asciiz "Taxa de HIT: "
s_tm:    .asciiz "  Taxa de MISS: "
s_sub:   .asciiz "Substituicoes de linhas validas: "
s_erro:  .asciiz "Erro na execucao simulada, codigo: "

	
	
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
    jal rodar_simulacoes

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
	#a0 = endereco validado, a1 = tipo (0 FETCH, 1 LW) -> leitura col cache
	addi $sp, $sp, -4
	sw $ra, 0($sp)
	jal cache_acessar
	move $v1, $zero #status ok
	lw $ra, 0($sp)
	addi $sp, $sp, 4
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

	#a0 = endereco validado, a1 = valor -> escrita col cache (tipo 2 = SW)
	move $a2, $a1 #valor vai em a2
	li $a1, 2 #tipo SW
	addi $sp, $sp, -4
	sw $ra, 0($sp)
	jal cache_acessar
	move $v1, $zero #status ok
	lw $ra, 0($sp)
	addi $sp, $sp, 4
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

		#1. FETCH: busca instrucao no endereco PC_simulado col ler_palavra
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

configurar_cache:
	#entrada a0 = modo (0 = direto, 1 = two-way)
	sw $a0, cache_modo
	bne $a0, $zero, cfg_two
	
	# endereço de 10 bits
	
	# Direto tag(4), idx(3), offset(3). 8 linhas e 1 col
	li $t0, 1
	sw $t0, cache_cols
	li $t0, 7
	sw $t0, idx_mask
	li $t0, 3
	sw $t0, tag_size
	jr $ra
	 
   	# Two-way tag(5), idx(2), offset(3). 4 linhas e 2 cols
	cfg_two:
	li $t0, 2
	sw $t0, cache_cols
	li $t0, 3
	sw $t0, idx_mask
	li $t0, 2
	sw $t0, tag_size
	jr $ra

cache_reset:
	la $t0, cache
	li $t1, 0
	cr_loop_cache: #zera mem
		beq $t1, 127, cr_fim_cache
		addu $t2, $t0, $t1
		sw $zero, 0($t2)
		addi $t1, $t1, 4
		j cr_loop_cache
	cr_fim_cache:
	la $t0, stats
	li $t1, 0
	cr_loop_stats: #zera stats
		beq $t1, 32, cr_fim_stats
		addu $t2, $t0, $t1
		sw $zero, 0($t2)
		addi $t1, $t1, 4
		j cr_loop_stats
	cr_fim_stats:
	la $t0, lru_pile
	li $t1, 0
	cr_loop_cache: #zera lru
		beq $t1, 16, cr_fim_cache
		addu $t2, $t0, $t1
		sw $zero, 0($t2)
		addi $t1, $t1, 4
		j cr_loop_cache
	cr_fim_cache:
	sw $zero, ac_seq
	jr $ra

cache_acessar:
	#entrada: a0 = endereco (alinhado e validado), a1 = tipo (0 FETCH, 1 LW, 2 SW), a2 = valor a gravar (so SW)
	#saida:   v0 = palavra lida (ou gravada, no SW), $v1 = (1 Hit, 0 Miss)
	addi $sp, $sp, -4
	sw $ra, 0($sp)
	li $a3, 0                      #a3 = houve substituicao de linha valida?

	#decomposicao do endereco (mascaras de and)
	srl  $t0, $a0, 3               #t0 = numero do bloco (addr/8)
	lw   $t1, idx_mask
	and  $t2, $t0, $t1             #t2 = INDEX
	lw   $t1, tag_size
	srlv $t3, $t0, $t1             #t3 = TAG
	srl  $t4, $a0, 2
	andi $t4, $t4, 1               #t4 = qual palavra do bloco (0 ou 1)

	#debbug
	sw $a0, ac_addr
	sw $a1, ac_tipo
	sw $t0, ac_bloco
	sw $t2, ac_idx
	sw $t3, ac_tag

	#endereco da da linha = cache + (linha * col) * 16 
	lw   $t5, cache_cols           #t5 = cols por linha
	mul  $t6, $t2, $t5
	sll  $t6, $t6, 4
	la   $t7, cache
	addu $t6, $t6, $t7             #t6 = &linha

	#procura  tag na linh
	li $t7, 0                      #t7 = col atual
	ca_busca:
		beq $t7, $t5, ca_miss
		sll $t8, $t7, 4 # tradução offset
		addu $t8, $t8, $t6         #t8 = &linha + offset 
		lw $t9, 0($t8)             #valid
		beq $t9, $zero, ca_prox
		lw $t9, 4($t8)             #tag
		beq $t9, $t3, ca_hit
	ca_prox:
		addi $t7, $t7, 1
		j ca_busca

	ca_hit:
		li $v1, 1                 
		j ca_acesso

	ca_miss:
		li $v1, 0                 
		li $t7, 0
		
	ca_vit: #política de sobrescrição busca por col invalida
		beq $t7, $t5, ca_vit_lru #caso nenhuma invalida, lru
		
		#col addr = linha + (col * 16)
		sll $t8, $t7, 4
		addu $t8, $t8, $t6
		
		lw $t9, 0($t8) # valid
		beq $t9, $zero, ca_preenche # col invalida, escreve
		
		addi $t7, $t7, 1 #i++
		j ca_vit

	ca_vit_lru:
		li $a3, 1 # subs flag
		
		#caso one way, subs col 0 
		li $t7, 0
		li $t9, 1
		beq $t5, $t9, ca_vit_ #num de cols == 1
		
       		# Consulta lru
		la $t9, lru_pile
		sll $t0, $t2, 2 # t0 (offset) = idx * 4
		addu $t9, $t9, $t0 # &lru + offset
		lw $t7, 0($t9)          
		
	ca_vit_fim:
		sll $t8, $t7, 4
		addu $t8, $t8, $t6         #t8 = vit idx

	ca_preenche: # preenche em t8
		#traz o bloco inteiro (8 bytes) da ram simulada
		
		srl $t0, $a0, 3
		sll $t0, $t0, 3            #endereco do inicio do bloco, sem offset
		la $t9, memoria
		addu $t0, $t0, $t9
		
		lw $t9, 0($t0)
		sw $t9, 8($t8)             #palavra 0
		lw $t9, 4($t0)
		sw $t9, 12($t8)            #palavra 1
		sw $t3, 4($t8)             #tag
		li $t9, 1
		sw $t9, 0($t8)             #valid = 1

	ca_acesso:
		#aqui o bloco ja esta na cache: t8 = &linha, t7 = col
		#atualiza LRU (so two-way): a LRU passa a ser a outra col
		li $t9, 2
		bne $t5, $t9, ca_op
		la $t9, cache
		addi $t9, $t9, 128
		sll $t0, $t2, 2
		addu $t9, $t9, $t0
		li $t0, 1
		subu $t0, $t0, $t7
		sw $t0, 0($t9)

	ca_op:
		li $t0, 2
		beq $a1, $t0, ca_escrita

		#leitura (FETCH/LW): devolve a palavra do bloco
		sll $t0, $t4, 2
		addu $t0, $t0, $t8
		lw $v0, 8($t0)
		j ca_stats

	ca_escrita:
		#write-through
		sll $t0, $t4, 2
		addu $t0, $t0, $t8
		sw $a2, 8($t0)
		la $t0, memoria
		addu $t0, $t0, $a0
		sw $a2, 0($t0)
		move $v0, $a2

	ca_stats:
		la $t0, stats
		sll $t9, $a1, 3            #tipo * 8
		addu $t0, $t0, $t9
		li $t9, 1
		subu $t9, $t9, $v1         #HIT -> 0, MISS -> 1
		sll $t9, $t9, 2
		addu $t0, $t0, $t9         #&hits ou &misses do tipo
		lw $t9, 0($t0)
		addi $t9, $t9, 1
		sw $t9, 0($t0)

		la $t0, stats
		beq $a3, $zero, ca_seq
		lw $t9, 24($t0)            #substituicoes
		addi $t9, $t9, 1
		sw $t9, 24($t0)
	ca_seq:
		lw $t9, 28($t0)            #contador de acessos
		addi $t9, $t9, 1
		sw $t9, 28($t0)
		sw $t9, ac_seq
		sw $v1, ac_hit
		sw $a3, ac_subst

		lw $t0, trace_ativo
		beq $t0, $zero, ca_fim
		addi $sp, $sp, -4
		sw $v0, 0($sp)
		jal imprimir_traco
		lw $v0, 0($sp)
		addi $sp, $sp, 4

	ca_fim:
		lw $ra, 0($sp)
		addi $sp, $sp, 4
		jr $ra

# Rastreamento e relatorio
pr_str_int:
	#a0 = texto, a1 = inteiro (a1 preservado)
	li $v0, 4
	syscall
	li $v0, 1
	move $a0, $a1
	syscall
	jr $ra

pr_percent:
	#a0 = parte, a1 = total -> imprime "NN,NN%" (arredondado)
	beq $a1, $zero, pp_zero
	li $t0, 10000
	mul $t0, $a0, $t0
	srl $t1, $a1, 1
	addu $t0, $t0, $t1             #soma metade do divisor p/ arredondar
	div $t0, $a1
	mflo $t0                       #percentual em centesimos
	li $t1, 100
	div $t0, $t1
	mflo $t2                       #parte inteira
	mfhi $t3                       #duas casas decimais
	li $v0, 1
	move $a0, $t2
	syscall
	li $v0, 11
	li $a0, 44                     #','
	syscall
	slti $t4, $t3, 10
	beq $t4, $zero, pp_dec
	li $v0, 1
	li $a0, 0
	syscall
	pp_dec:
	li $v0, 1
	move $a0, $t3
	syscall
	j pp_fim
	pp_zero:
	li $v0, 1
	li $a0, 0
	syscall
	pp_fim:
	li $v0, 11
	li $a0, 37                     #'%'
	syscall
	jr $ra

imprimir_traco:
	addi $sp, $sp, -4
	sw $ra, 0($sp)
	la $a0, s_hash
	lw $a1, ac_seq
	jal pr_str_int
	lw $t0, ac_tipo
	sll $t0, $t0, 3
	la $a0, s_tipos
	addu $a0, $a0, $t0
	li $v0, 4
	syscall
	la $a0, s_end
	lw $a1, ac_addr
	jal pr_str_int
	la $a0, s_bloco
	lw $a1, ac_bloco
	jal pr_str_int
	la $a0, s_tag
	lw $a1, ac_tag
	jal pr_str_int
	la $a0, s_idx
	lw $a1, ac_idx
	jal pr_str_int
	la $a0, s_off
	lw $a1, ac_addr
	andi $a1, $a1, 7
	jal pr_str_int
	lw $t0, ac_hit
	la $a0, s_miss
	beq $t0, $zero, it_res
	la $a0, s_hit
	it_res:
	li $v0, 4
	syscall
	lw $t0, ac_subst
	beq $t0, $zero, it_nl
	la $a0, s_subst
	li $v0, 4
	syscall
	it_nl:
	la $a0, s_nl
	li $v0, 4
	syscall
	lw $ra, 0($sp)
	addi $sp, $sp, 4
	jr $ra

pr_bloco_stats:
	#a0 = titulo, a1 = hits, a2 = misses
	addi $sp, $sp, -16
	sw $ra, 12($sp)
	sw $s0, 8($sp)
	sw $s1, 4($sp)
	sw $s2, 0($sp)
	move $s0, $a1                  #hits
	move $s1, $a2                  #misses
	addu $s2, $s0, $s1             #acessos
	li $v0, 4
	syscall                        #titulo (ainda em a0)
	la $a0, s_acc
	move $a1, $s2
	jal pr_str_int
	la $a0, s_hits
	move $a1, $s0
	jal pr_str_int
	la $a0, s_miss2
	move $a1, $s1
	jal pr_str_int
	la $a0, s_nl
	li $v0, 4
	syscall
	la $a0, s_th
	li $v0, 4
	syscall
	move $a0, $s0
	move $a1, $s2
	jal pr_percent
	la $a0, s_tm
	li $v0, 4
	syscall
	move $a0, $s1
	move $a1, $s2
	jal pr_percent
	la $a0, s_nl
	li $v0, 4
	syscall
	lw $s2, 0($sp)
	lw $s1, 4($sp)
	lw $s0, 8($sp)
	lw $ra, 12($sp)
	addi $sp, $sp, 16
	jr $ra

imprimir_relatorio:
	addi $sp, $sp, -8
	sw $ra, 4($sp)
	sw $s0, 0($sp)
	la $s0, stats
	#global = soma dos tres tipos
	lw $t1, 0($s0)
	lw $t2, 8($s0)
	addu $t1, $t1, $t2
	lw $t2, 16($s0)
	addu $a1, $t1, $t2             #hits
	lw $t1, 4($s0)
	lw $t2, 12($s0)
	addu $t1, $t1, $t2
	lw $t2, 20($s0)
	addu $a2, $t1, $t2             #misses
	la $a0, s_glob
	jal pr_bloco_stats
	la $a0, s_f
	lw $a1, 0($s0)
	lw $a2, 4($s0)
	jal pr_bloco_stats
	la $a0, s_l
	lw $a1, 8($s0)
	lw $a2, 12($s0)
	jal pr_bloco_stats
	la $a0, s_s
	lw $a1, 16($s0)
	lw $a2, 20($s0)
	jal pr_bloco_stats
	la $a0, s_sub
	lw $a1, 24($s0)
	jal pr_str_int
	la $a0, s_nl
	li $v0, 4
	syscall
	lw $s0, 0($sp)
	lw $ra, 4($sp)
	addi $sp, $sp, 8
	jr $ra

rodar_simulacoes:
	#executa o mesmo programa duas vezes: 0 = direto, 1 = two-way
	addi $sp, $sp, -8
	sw $ra, 4($sp)
	sw $s6, 0($sp)
	li $s6, 0
	rs_loop:
		move $a0, $s6
		jal configurar_cache
		jal reset_maquina
		jal cache_reset
		la $a0, s_dir
		beq $s6, $zero, rs_titulo
		la $a0, s_two
	rs_titulo:
		li $v0, 4
		syscall
		jal executar_programa
		bne $v0, $zero, rs_erro
	rs_relatorio:
		jal imprimir_relatorio
		addi $s6, $s6, 1
		li $t0, 2
		bne $s6, $t0, rs_loop
		lw $s6, 0($sp)
		lw $ra, 4($sp)
		addi $sp, $sp, 8
		jr $ra
	rs_erro:
		move $a1, $v0
		la $a0, s_erro
		jal pr_str_int
		la $a0, s_nl
		li $v0, 4
		syscall
		j rs_relatorio