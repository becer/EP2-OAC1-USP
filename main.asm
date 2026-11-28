.data
FileDir: .asciiz "programa1.txt"
FileBuffer: .space 1024

.text
.globl main

main:

	# open file
	li $v0, 13         # open code
	la $a0, FileDir    # search directory
	li $a1, 0          # read-only mode
	syscall
	move $s0, $v0      # Save file address in s0
	
	# read
	li $v0, 14         # read code
	move $a0, $s0      # load file address to a0
	la $a1, FileBuffer # buffer vec
	li $a2, 1024       # buffer size
	syscall
	
	# print
	li $v0, 4          # print null terminated string
	la $a0, FileBuffer # string start addr
	syscall
	
	# close
	li $v0, 16         # close code
	move $a0, $s0      # load file address to a0
	syscall 
	

