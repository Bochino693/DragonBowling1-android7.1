extends SceneTree
## TESTE DA TRAVA, DAS FICHAS E DO MENU DO OPERADOR com um ARDUINO DE MENTIRA
## (o firmware STRIKE_KIDS:17 do relé de pulso, simulado linha a linha):
##   xvfb-run godot3 --audio-driver Dummy --path . -s res://.teste/arduino.gd
## (precisa de tela: o Godot sem tela não recebe os eventos de entrada)
## Confere: na abertura a trava não mexe; modo livre = aberta (1 pulso);
## modo fichas sem crédito = fechada, START e bola pedem ficha; a ficha abre
## (e a mesma ficha repetida não conta duas vezes); a bola começa; o 2o START
## sem ficha para 2 não vale; a partida gasta a ficha e a trava fica aberta
## até o fim; no fim fecha; crédito parado fecha e o START abre de novo; o
## SELECT abre o menu do operador e ele volta ao jogo. Sai com código 1 se
## algo falhar.

class Arduino:
	extends Reference
	var linhas := []          # do Arduino para o jogo
	var recebidas := []       # do jogo para o Arduino
	var aberta := false       # a cancela de verdade
	var pulsos := 0
	var _estado := "fechada"
	func listar() -> String:
		return "/dev/bus/usb/001/002|1A86:7523|ch34x|1|USB Serial\n"
	func permissao_pendente() -> bool:
		return false
	func pedir_permissao(_n) -> String:
		return "ok"
	func abrir(_n, _b) -> void:
		_estado = "aberta"
	func estado() -> String:
		return _estado
	func erro() -> String:
		return ""
	func fechar() -> void:
		_estado = "fechada"
	func relatorio() -> String:
		return "Arduino de mentira\n"
	func auto_ok_ligado() -> bool:
		return false
	func ler() -> String:
		var t := PoolStringArray(linhas).join("\n")
		linhas.clear()
		return t
	func mandar(l: String) -> void:
		linhas.append(l)
	func escrever(l: String) -> bool:
		recebidas.append(l)
		match l:
			"PING":
				linhas.append("PONG:STRIKE_KIDS:17")
			"INFO?":
				linhas.append("INFO:STRIKE_KIDS:17:LEDS=1:SERVO=0:RELE=8:PONTE_H=0:REPOUSO=HHHHH:PULSO=1:FILA=0:SENSOR_TRAVA=FECHADA")
			"PORTA?":
				linhas.append("PORTA:ABERTA" if aberta else "PORTA:FECHADA")
			"PORTA:ABRE", "PORTA:FECHA":
				var quer: bool = l == "PORTA:ABRE"
				if quer != aberta:
					aberta = quer
					pulsos += 1
				linhas.append("PORTA:ABERTA" if aberta else "PORTA:FECHADA")
			"CALIBRA":
				linhas.append("CAL:OK:HHHHH")
		return true
	func mandou(l: String) -> int:
		return recebidas.count(l)

const TECLAS = {"start": KEY_1, "sel": KEY_5, "c": KEY_D, "x": KEY_S, "v": KEY_F}
var a: Arduino
var falhas := 0
var soltar := []

func _init():
	a = Arduino.new()
	change_scene("res://scene/abertura.tscn")
	_roteiro()

func checar(ok: bool, nome: String) -> void:
	print(("  ok   " if ok else "  FALHOU  ") + nome)
	if not ok:
		falhas += 1

func tecla(nome: String) -> void:
	for down in [true, false]:
		var ev = InputEventKey.new()
		ev.scancode = TECLAS[nome]
		ev.physical_scancode = TECLAS[nome]
		ev.pressed = down
		Input.parse_input_event(ev)
		yield(self, "idle_frame")
		yield(self, "idle_frame")

func espera(s: float) -> void:
	var fim = OS.get_ticks_msec() + int(s * 1000.0)
	while OS.get_ticks_msec() < fim:
		yield(self, "idle_frame")

func cena() -> String:
	var c = current_scene
	if c == null:
		return ""
	return c.filename if c.filename != "" else c.name

func ate_cena(nome: String, limite: float) -> void:
	var fim = OS.get_ticks_msec() + int(limite * 1000.0)
	while OS.get_ticks_msec() < fim and cena().find(nome) < 0:
		yield(self, "idle_frame")

func _roteiro():
	yield(self, "idle_frame")
	var ponte = root.get_node("ArduinoBridge")
	var trava = root.get_node("Trava")
	var ajustes = root.get_node("Ajustes")
	ajustes.definir("jogo", "modo_livre", true)
	ajustes.definir("jogo", "creditos_por_partida", 1)
	ajustes.definir("jogo", "fechar_sem_jogar", 3)
	ponte.usar_plugin(a)
	print("== abertura")
	yield(espera(1.5), "completed")
	checar(ponte.completo(), "o Arduino conectou (%s)" % ponte.status)
	checar(cena().find("abertura") >= 0, "ainda na abertura")
	checar(a.mandou("PORTA:ABRE") + a.mandou("PORTA:FECHA") == 0, "na abertura a trava não mexe")
	checar(a.mandou("FICHAS:SYNC") == 1, "FICHAS:SYNC ao conectar")
	yield(ate_cena("Main Menu", 30.0), "completed")
	yield(espera(1.5), "completed")
	print("== menu, modo livre")
	checar(cena().find("Main Menu") >= 0, "chegou ao menu")
	checar(a.mandou("MODO:LIVRE") == 1 and a.aberta and a.pulsos == 1, "modo livre: trava ABERTA com 1 pulso (%d)" % a.pulsos)
	checar(trava.texto_da_faixa() == "", "modo livre: nenhum aviso de ficha")
	a.mandar("FICHA:0")
	yield(espera(0.5), "completed")
	checar(ajustes.creditos == 0 and a.mandou("FICHA:OK:0") == 1, "modo livre: a ficha é confirmada e não vira crédito")
	print("== modo fichas, sem crédito")
	ajustes.definir("jogo", "modo_livre", false)
	yield(espera(1.0), "completed")
	checar(a.mandou("MODO:FICHAS") == 1 and not a.aberta and a.pulsos == 2, "modo fichas sem crédito: trava FECHADA (pulsos %d)" % a.pulsos)
	checar(trava.texto_da_faixa() == "INSIRA FICHA", "a tela pede INSIRA FICHA")
	yield(tecla("start"), "completed")
	yield(espera(0.3), "completed")
	checar(not current_scene.seletor_jogadores_ativo, "START sem ficha não começa")
	a.mandar("S:3")
	yield(espera(0.5), "completed")
	checar(not current_scene.seletor_jogadores_ativo, "a bola sem ficha não começa")
	print("== a ficha")
	a.mandar("FICHA:1")
	yield(espera(0.2), "completed")
	a.mandar("FICHA:1")
	yield(espera(1.0), "completed")
	checar(ajustes.creditos == 1, "1 ficha = 1 crédito (a mesma repetida não conta de novo): %d" % ajustes.creditos)
	checar(a.mandou("FICHA:OK:1") == 2, "FICHA:OK:1 a cada vez")
	checar(a.aberta and a.pulsos == 3, "a ficha ABRE a trava (pulsos %d)" % a.pulsos)
	print("== crédito parado")
	trava._espera_paga = 100000.0
	yield(espera(1.0), "completed")
	checar(trava.dormiu and not a.aberta, "crédito parado: a trava fecha e o crédito fica (%d)" % ajustes.creditos)
	print("== a bola é o START")
	a.mandar("S:2")
	yield(espera(1.0), "completed")
	checar(not trava.dormiu and a.aberta, "a bola acorda a trava (abre de novo)")
	checar(current_scene.seletor_jogadores_ativo and current_scene.pulsos_start == 1, "a bola abriu a escolha de jogadores")
	a.mandar("S:1")
	yield(espera(0.4), "completed")
	checar(current_scene.pulsos_start == 1, "a mesma bola em outro sensor não vira 2 jogadores")
	yield(tecla("start"), "completed")
	yield(espera(0.3), "completed")
	checar(current_scene.pulsos_start == 1, "2o START sem ficha para 2 jogadores não vale")
	print("== a partida")
	yield(ate_cena("game", 30.0), "completed")
	checar(cena().find("game") >= 0, "a partida começou")
	checar(ajustes.creditos == 0 and trava.em_partida, "a ficha foi gasta e a partida está valendo")
	var pulsos_no_comeco = a.pulsos
	Engine.time_scale = 6.0
	var fim = OS.get_ticks_msec() + 150000
	var n = 0
	while OS.get_ticks_msec() < fim and trava.em_partida:
		a.mandar("S:%d" % (2 + n % 3))
		n += 1
		yield(espera(1.2), "completed")
		if trava.em_partida and not a.aberta:
			checar(false, "a trava fechou no meio da partida")
			break
	Engine.time_scale = 1.0
	checar(not trava.em_partida, "a partida acabou (%d bolas)" % n)
	checar(cena().find("game") >= 0 and current_scene.jogo_finalizado, "tela de fim de jogo")
	yield(espera(1.5), "completed")
	checar(not a.aberta and a.pulsos == pulsos_no_comeco + 1, "fim da partida sem ficha: a trava FECHA com 1 pulso (%d -> %d)" % [pulsos_no_comeco, a.pulsos])
	print("== de volta ao menu e o menu do operador")
	yield(ate_cena("Main Menu", 90.0), "completed")
	yield(espera(1.5), "completed")
	checar(cena().find("Main Menu") >= 0, "voltou ao menu")
	yield(tecla("sel"), "completed")
	yield(ate_cena("Operador", 10.0), "completed")
	yield(espera(0.8), "completed")
	checar(cena() == "Operador", "SELECT abre o menu do operador (%s)" % cena())
	if cena() == "Operador":
		var op = current_scene
		yield(tecla("c"), "completed")     # C no 1o item: Modo livre NÃO -> SIM
		yield(espera(1.0), "completed")
		checar(ajustes.modo_livre() and a.aberta, "menu: modo livre = SIM abre a trava na hora")
		op._sel = 7                        # TESTE DA PORTA
		op.comando("ok")
		yield(espera(0.3), "completed")
		checar(op._porta and trava.em_teste, "teste da porta aberto")
		var antes = a.pulsos
		op.comando("ok")
		yield(espera(1.0), "completed")
		checar(not a.aberta and a.pulsos == antes + 1, "teste da porta: C fecha (1 pulso)")
		op.comando("sair")
		yield(espera(1.0), "completed")
		checar(a.aberta and not trava.em_teste, "saiu do teste: a trava volta como estava")
		yield(tecla("sel"), "completed")
		yield(ate_cena("Main Menu", 10.0), "completed")
		checar(cena().find("Main Menu") >= 0, "SELECT volta ao jogo")
	print("TESTE DO ARDUINO: " + ("OK" if falhas == 0 else "FALHOU (%d)" % falhas))
	quit(1 if falhas > 0 else 0)
