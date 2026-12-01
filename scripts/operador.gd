extends Control

## MENU DO OPERADOR — o botão de CONFIGURAÇÃO da máquina (o SELECT da placa
## Zero Delay, ou o botão ligado no A0 do Arduino) entra aqui, e apertado de
## novo volta ao jogo. É o mesmo menu do Strike Kids (scripts/operador.gd de
## lá), com os mesmos nomes e a mesma navegação nos itens em comum: quem
## opera uma máquina opera a outra, e o mesmo Arduino serve nas duas.
##
## Aqui se escolhe o MODO (livre ou fichas) e se testa tudo o que passa pelo
## Arduino: os 5 sensores da pista (ao vivo), o moedeiro, o START e a TRAVA
## (cancela) das bolas.
##
## Navegação com os próprios sensores/botões da máquina:
##   X (meio-esquerda) = sobe        V (meio-direita) = desce
##   Z (esquerda)      = diminui     B (direita)      = aumenta
##   C (centro) ou START = escolher  CONFIGURAÇÃO     = voltar ao jogo
## Pelo CONTROLE REMOTO da TV Box: setas (cima/baixo andam, esquerda/direita
## mudam o valor), OK escolhe, VOLTAR (ou MENU) sai. No PC: setas, Enter e Esc.
##
## SEM .tscn: este script monta a tela inteira (ArcadeControls.cena_do_operador
## cria a cena só com ele). Um botão da placa que ainda não tem função
## (placa nova, sem mapeamento) abre direto a tela de CONFIGURAR BOTÕES.
## Sem ninguém mexer por SEM_TOQUE_S, volta sozinho ao jogo.

const MENU := "res://scene/Main Menu.tscn"
const FONTE := "res://fonts/painel_arcade.ttf"
const SEM_TOQUE_S := 120.0

## [rótulo, seção, chave, tipo, opções] — rótulos, seções e chaves iguais
## aos do Strike Kids.
const ITENS := [
	["Modo livre (sem ficha e sem trava)", "jogo", "modo_livre", "bool", []],
	["Fichas por jogador", "jogo", "creditos_por_partida", "int", [1, 5]],
	["Fechar a trava sem jogar (min; 0 = nunca)", "jogo", "fechar_sem_jogar", "int", [0, 30]],
	["> ZERAR CRÉDITOS", "", "creditos", "acao", []],
	["> TESTE DOS SENSORES", "", "teste", "acao", []],
	["> CALIBRAR SENSORES (pista vazia)", "", "calibrar", "acao", []],
	["Sensores invertidos (direita/esquerda)", "arduino", "sensores_invertidos", "bool", []],
	["> TESTE DA PORTA (trava das bolas)", "", "porta", "acao", []],
	["Porta invertida", "arduino", "porta_invertida", "bool", []],
	["Porta: tempo do motor (ponte H)", "arduino", "porta_tempo", "lista",
		[500, 800, 1000, 1200, 1500, 2000, 2500, 3000, 4000, 5000, 6000, 8000, 10000]],
	["Porta: fim de curso (ponte H, A3/A4)", "arduino", "porta_fim_de_curso", "bool", []],
	["> CONFIGURAR BOTÕES DA PLACA", "", "botoes", "acao", []],
	["> ABRIR O JOGO AO LIGAR (instalação)", "", "instalacao", "acao", []],
	["> SERVIÇO ABRIR AO LIGAR E ARDUINO", "", "auto_ok", "acao", []],
	["> SAIR PARA A TELA DA TV (15 min, ajustes, outros apps)", "", "sair_tv", "acao", []],
	["> DEVOLVER A TV (o jogo para de abrir sozinho)", "", "devolver", "acao", []],
	["> RESTAURAR PADRÃO DE FÁBRICA", "", "padrao", "acao", []],
	["> VOLTAR AO JOGO", "", "voltar", "acao", []],
]

const COR_TITULO := Color(0.55, 0.92, 1.0)
const COR_ESCOLHIDO := Color(1.0, 0.86, 0.2)
const COR_LINHA := Color(1, 1, 1, 0.85)

var _sel := 0
var _linhas: Array = []
var _info: Label
var _teste_rotulo: Label
var _teste := false            # teste dos sensores
var _teste_contagem := [0, 0, 0, 0, 0]
var _porta := false            # teste da porta
var _porta_antes := false      # como a trava estava antes do teste (volta assim)
var _calibrando := false       # calibração dos sensores
var _saindo := false
var _devolver_ms := 0          # DEVOLVER A TV: o 1o aperto (o 2o em 5 s confirma)
var _parado := 0.0
var _fonte = null


func _ready() -> void:
	Tela.cobrir(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fonte = load(FONTE) if ResourceLoader.exists(FONTE) else null
	_montar()
	ArduinoBridge.connect("mudou", self, "_arduino_mudou")
	Ajustes.connect("mudaram", self, "_atualizar")
	ArduinoBridge.send_led("MENU")
	_atualizar()


func _exit_tree() -> void:
	# saiu de qualquer jeito: o teste acaba e a regra da trava volta a mandar
	if _teste:
		ArduinoBridge.modo_teste(false)
	Trava.em_teste = false


func _montar() -> void:
	var T: Vector2 = Tela.TAMANHO
	var fundo := ColorRect.new()
	fundo.color = Color(0.015, 0.025, 0.05)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fundo.rect_size = T
	add_child(fundo)
	_rotulo("DRAGON BOWLING  ·  OPERADOR", Vector2(0, 90), 44, COR_TITULO)
	var y := 210.0
	for i in ITENS.size():
		var l := _rotulo("", Vector2(50, y), 26, COR_LINHA)
		l.align = Label.ALIGN_LEFT
		l.rect_size.x = T.x - 100
		l.clip_text = true
		_linhas.append(l)
		y += 52.0
	_info = _rotulo("", Vector2(40, y + 30.0), 21, Color(1, 1, 1, 0.72))
	_info.rect_size = Vector2(T.x - 80, 380)
	_info.valign = Label.VALIGN_TOP
	_info.autowrap = true
	_teste_rotulo = _rotulo("", Vector2(40, 200), 30, Color.white)
	_teste_rotulo.rect_size = Vector2(T.x - 80, 1240)
	_teste_rotulo.valign = Label.VALIGN_TOP
	_teste_rotulo.autowrap = true
	_teste_rotulo.visible = false


func _rotulo(texto: String, pos: Vector2, tamanho: int, cor: Color) -> Label:
	var l := Label.new()
	l.text = texto
	l.rect_position = pos
	l.rect_size = Vector2(Tela.TAMANHO.x, tamanho * 1.6)
	l.align = Label.ALIGN_CENTER
	l.valign = Label.VALIGN_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _fonte != null:
		Compat.fonte(l, _fonte)
	Compat.tamanho(l, tamanho)
	l.add_color_override("font_color", cor)
	l.add_color_override("font_outline_modulate", Color.black)
	Compat.contorno(l, 6)
	add_child(l)
	return l


func _em_teste() -> bool:
	return _teste or _porta or _calibrando


func _valor_texto(item: Array) -> String:
	if item[3] == "acao":
		if item[2] == "creditos":
			return "%d" % Ajustes.creditos
		if item[2] == "auto_ok" and ArduinoBridge.tem_plugin():
			return "LIGADO" if ArduinoBridge.auto_ok_ligado() else "DESLIGADO"
		if item[2] == "instalacao" and ArduinoBridge.tem_plugin():
			if not _abre_ao_ligar_ligado():
				return "DESLIGADO (TV DEVOLVIDA)"
			return "OK" if _abre_ao_ligar() == 2 else "FALTA (%d de 2)" % _abre_ao_ligar()
		if item[2] == "devolver" and _devolver_ms > 0:
			return "APERTE DE NOVO PARA CONFIRMAR"
		return ""
	var v = Ajustes.valor(item[1], item[2])
	if item[2] == "porta_tempo" or item[2] == "porta_fim_de_curso":
		# só a ponte H usa; o Arduino do relé (arduino/1_RELE_principal) ignora
		var t := _segundos(int(v)) if item[2] == "porta_tempo" else ("SIM" if bool(v) else "NÃO")
		return t + ("  ·  relé: não usa" if ArduinoBridge.sem_ponte() else "")
	if item[3] == "bool":
		return "SIM" if bool(v) else "NÃO"
	return str(v)


## 1500 -> "1,5 s"
static func _segundos(ms: int) -> String:
	var t := "%d" % (ms / 1000)
	if ms % 1000 != 0:
		t += ",%d" % ((ms % 1000) / 100)
	return t + " s"


func _atualizar() -> void:
	if _linhas.empty():
		return
	var em_teste := _em_teste()
	for i in ITENS.size():
		var item: Array = ITENS[i]
		var l: Label = _linhas[i]
		var v := _valor_texto(item)
		l.visible = not em_teste
		l.text = ("▶  " if i == _sel else "     ") + str(item[0]) + ("" if v == "" else ":   " + v)
		l.add_color_override("font_color", COR_ESCOLHIDO if i == _sel else COR_LINHA)
	_info.visible = not em_teste
	var modo := "MODO LIVRE" if Ajustes.modo_livre() else "MODO FICHAS  ·  CRÉDITOS: %d" % Ajustes.creditos
	var trava := "-"
	if ArduinoBridge.completo() and ArduinoBridge.porta_decidida():
		trava = "ABERTA" if ArduinoBridge.porta_quer else "FECHADA"
	_info.text = "X SOBE  ·  V DESCE  ·  Z DIMINUI  ·  B AUMENTA  ·  C/START ESCOLHE  ·  CONFIGURAÇÃO VOLTA\n" + \
		"CONTROLE DA TV BOX: SETAS ANDAM E MUDAM  ·  OK ESCOLHE  ·  VOLTAR SAI\n\n" + \
		"%s  ·  TRAVA: %s\nPARTIDAS: %d  ·  FICHAS: %d\n\n%s" % [modo, trava, Ajustes.contador("partidas"),
		Ajustes.contador("moedas"), ArduinoBridge.status]


func _arduino_mudou() -> void:
	if _teste:
		_mostrar_teste("")
	elif _porta:
		_mostrar_porta()
	elif _calibrando:
		_mostrar_calibracao()
	else:
		_atualizar()


func _process(delta: float) -> void:
	if _saindo:
		return
	_parado += delta
	if _parado >= SEM_TOQUE_S:
		_sair()


func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		ArcadeControls.eh_da_placa(event)
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or ArcadeControls.eh_do_arduino(event)):
		return
	if _saindo:
		return
	_parado = 0.0
	if ArcadeControls.eh_credito(event):
		return   # a ficha com o menu aberto: quem conta é a Trava
	get_tree().set_input_as_handled()
	var cmd := ""
	if event is InputEventKey:
		# CONTROLE REMOTO da TV Box e teclado do PC (no Android: setas = D-pad,
		# OK = Enter, VOLTAR = Back, e a tecla MENU)
		cmd = {KEY_UP: "sobe", KEY_DOWN: "desce", KEY_LEFT: "menos", KEY_RIGHT: "mais",
			KEY_ENTER: "ok", KEY_KP_ENTER: "ok", KEY_ESCAPE: "sair", KEY_BACK: "sair",
			KEY_MENU: "sair"}.get((event as InputEventKey).scancode, "")
	if cmd == "":
		if event is InputEventJoypadButton and ArcadeControls.sem_funcao(event):
			# placa sem mapeamento: direto para a tela de configurar os botões
			_ir_para_botoes()
			return
		if ArcadeControls.eh_config(event):
			cmd = "sair"
		elif ArcadeControls.eh_start(event):
			cmd = "ok"
		else:
			var z: String = ArcadeControls.tecla_jogada(event)
			if _teste and z != "":
				var i: int = ["Z", "X", "C", "V", "B"].find(z)
				_teste_contagem[i] += 1
				_mostrar_teste(z)
				return
			cmd = {"X": "sobe", "V": "desce", "Z": "menos", "B": "mais", "C": "ok"}.get(z, "")
	if cmd != "":
		comando(cmd)


## Um comando do menu (dos botões da máquina, do teclado ou do controle
## remoto da TV Box).
func comando(cmd: String) -> void:
	if _porta and cmd == "ok":
		# teste da porta: C ou START abre/fecha; CONFIGURAÇÃO sai
		ArduinoBridge.porta(not ArduinoBridge.porta_quer)
		_mostrar_porta()
		return
	if _porta and (cmd == "menos" or cmd == "mais"):
		# relé de pulso: a trava de verdade está ao contrário do que a tela
		# diz - o Arduino acerta e dá o pulso que falta
		ArduinoBridge.acertar_porta()
		_mostrar_porta()
		return
	if _em_teste():
		if cmd == "sair" or (cmd == "ok" and not _porta):
			_sair_do_teste()
		return
	match cmd:
		"sobe":
			_sel = (_sel - 1 + ITENS.size()) % ITENS.size()
		"desce":
			_sel = (_sel + 1) % ITENS.size()
		"menos":
			_mudar(-1)
		"mais":
			_mudar(1)
		"ok":
			_acao()
		"sair":
			_sair()
			return
	_atualizar()


func _mudar(d: int) -> void:
	var item: Array = ITENS[_sel]
	var v = Ajustes.valor(item[1], item[2])
	match item[3]:
		"int":
			v = int(clamp(int(v) + d, item[4][0], item[4][1]))
		"bool":
			v = not bool(v)
		"lista":
			var op: Array = item[4]
			v = op[(op.find(v) + d + op.size()) % op.size()]
		_:
			return
	# (trocou o MODO ou as fichas por jogador: a trava já fica como o modo
	# manda, na hora - a regra é da Trava, que ouve os ajustes)
	Ajustes.definir(item[1], item[2], v)
	if item[2] == "modo_livre" and not bool(v):
		# MODO FICHAS: o Arduino passa a ser necessário (moedeiro e trava) -
		# o operador está aqui com o controle: a janela do USB já pode vir
		ArduinoBridge.pedir_permissao_agora()
	if item[2] == "porta_invertida":
		ArduinoBridge.reenviar_porta()
	if item[2] == "porta_tempo" or item[2] == "porta_fim_de_curso":
		ArduinoBridge.enviar_ponte()


func _acao() -> void:
	var item: Array = ITENS[_sel]
	if item[3] != "acao":
		_mudar(1)
		return
	match item[2]:
		"teste":
			ArduinoBridge.pedir_permissao_agora()
			_teste = true
			_teste_contagem = [0, 0, 0, 0, 0]
			_entrar_no_teste()
			ArduinoBridge.modo_teste(true)
			_mostrar_teste("")
		"calibrar":
			ArduinoBridge.pedir_permissao_agora()
			_calibrando = true
			_entrar_no_teste()
			ArduinoBridge.calibrar()
			_mostrar_calibracao()
		"porta":
			ArduinoBridge.pedir_permissao_agora()
			_porta = true
			# a regra da trava espera enquanto o teste mexe nela (começa como
			# ela está: entrar no teste não dá pulso)
			Trava.em_teste = true
			_porta_antes = ArduinoBridge.porta_quer
			_entrar_no_teste()
			_mostrar_porta()
		"creditos":
			# as fichas de teste, ou o crédito que ficou esquecido: zera (a
			# trava fecha na hora, se o modo é o de fichas)
			Ajustes.zerar_creditos()
		"botoes":
			_ir_para_botoes()
		"instalacao":
			# volta ao menu do jogo e roda a instalação (uma janela do
			# Android por vez, com o aviso na tela)
			Trava.instalar_no_menu()
			_sair()
		"auto_ok":
			# o serviço "Dragon Bowling: abrir ao ligar e Arduino" (aperta OK
			# na janela do USB nas TVs sem "Sempre"): abre a página do Android
			# para ligar - na volta, a linha mostra LIGADO
			_aviso_do_android("SERVIÇO ABRIR AO LIGAR (só na TV Box)", "pedir_auto_ok",
				"NA TELA DO ANDROID, LIGUE \"DRAGON BOWLING: ABRIR AO LIGAR E ARDUINO\",\nCONFIRME E APERTE VOLTAR (UMA VEZ SÓ)")
		"sair_tv":
			# por 15 min nada traz o jogo de volta (nem o HOME); abrir o Dragon
			# Bowling pela lista de apps volta na hora
			_aviso_do_android("SAIR PARA A TELA DA TV (só na TV Box)", "sair_para_tv", "")
		"devolver":
			# dois apertos (um aperto sem querer não devolve a TV)
			var agora := Time.get_ticks_msec()
			if _devolver_ms > 0 and agora - _devolver_ms < 5000:
				_devolver_ms = 0
				_aviso_do_android("DEVOLVER A TV (só na TV Box)", "devolver_tv", "")
			else:
				_devolver_ms = agora
				get_tree().create_timer(5.0, true).connect("timeout", self, "_fim_devolver")
		"padrao":
			Ajustes.restaurar_padrao()
			ArduinoBridge.enviar_ponte()   # a ponte H volta ao de fábrica também
			ArduinoBridge.reenviar_porta()
		"voltar":
			_sair()


func _fim_devolver() -> void:
	_devolver_ms = 0
	_atualizar()


## O abrir ao ligar está ligado? (false = a TV foi devolvida)
func _abre_ao_ligar_ligado() -> bool:
	var p: Object = ArduinoBridge.plugin()
	return p == null or not p.has_method("abre_ao_ligar_ligado") or bool(p.call("abre_ao_ligar_ligado"))


## Os dois caminhos que sempre abrem o jogo ao ligar: o jogo é a TELA
## INICIAL da TV e o serviço "abrir ao ligar e Arduino" está ligado (0 a 2).
func _abre_ao_ligar() -> int:
	var p: Object = ArduinoBridge.plugin()
	if p == null:
		return 0
	var n := 0
	if p.has_method("tela_inicial") and str(p.call("tela_inicial")) == "jogo":
		n += 1
	if ArduinoBridge.auto_ok_ligado():
		n += 1
	return n


## Um item que abre uma tela do Android (pelo plugin do Arduino): fora da TV
## Box, só explica; com a dica, ela aparece por cima antes de a tela abrir.
func _aviso_do_android(titulo: String, metodo: String, dica: String) -> void:
	var p: Object = ArduinoBridge.plugin()
	if p == null or not p.has_method(metodo):
		Trava.avisar(titulo, 1.6)
		return
	if dica != "":
		Trava.aviso_android(dica)
		get_tree().create_timer(6.0, true).connect("timeout", Trava, "aviso_android", [""])
	p.call(metodo)


## De volta dos ajustes do Android: a linha do serviço mostra o novo estado.
func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_FOCUS_IN and not _linhas.empty() and not _em_teste():
		_atualizar()


func _entrar_no_teste() -> void:
	for l in _linhas:
		l.visible = false
	_info.visible = false
	_teste_rotulo.visible = true
	_teste_rotulo.text = ""


func _sair_do_teste() -> void:
	if _teste:
		ArduinoBridge.modo_teste(false)
	if _porta:
		# a trava volta para onde estava antes do teste (e a regra volta a mandar)
		ArduinoBridge.porta(_porta_antes)
		Trava.em_teste = false
	_teste = false
	_porta = false
	_calibrando = false
	_teste_rotulo.visible = false
	_teste_rotulo.text = ""
	_atualizar()


## Volta ao jogo (o menu principal), por trás da cortina.
func _sair() -> void:
	if _saindo:
		return
	_saindo = true
	if _em_teste():
		_sair_do_teste()
	var cena = GameConfig.precarregados.get(MENU)
	Cortina.trocar_para(get_tree(), cena if cena is PackedScene else MENU)


func _ir_para_botoes() -> void:
	if _saindo:
		return
	_saindo = true
	if _em_teste():
		_sair_do_teste()
	ArcadeControls.ir_para_botoes()


## As primeiras linhas do relatório do Arduino (USB, chip, firmware), para
## quando ele não está conectado.
func _relatorio_arduino() -> String:
	var linhas: Array = Array(ArduinoBridge.relatorio().split("\n"))
	return PoolStringArray(linhas.slice(0, 11)).join("\n")


## Teste da porta: o que o jogo pediu e o que o Arduino confirmou.
func _mostrar_porta() -> void:
	var t := "TESTE DA PORTA (trava das bolas)\n\n"
	if ArduinoBridge.completo():
		var pedida: String = "ABERTA" if ArduinoBridge.porta_quer else "FECHADA"
		var confirmada: String = "ABERTA" if ArduinoBridge.porta_aberta else "FECHADA"
		t += "Porta: %s\n" % pedida
		t += ("(o Arduino confirmou)" if confirmada == pedida else "(esperando o Arduino...)") + "\n\n"
		if ArduinoBridge.aviso == "PORTA_TRAVOU":
			t += "A PORTA NÃO CHEGOU: confira a cancela, o sensor dela, o motor e a ligação\n\n"
		t += _texto_ponte() + "\n\n"
		t += "C ou START: abre / fecha\nCONFIGURAÇÃO: sai (a porta volta como estava)\n\n"
		if ArduinoBridge.rele_de_pulso():
			t += "Mudanças mandadas (1 pulso cada): %d\n" % ArduinoBridge.porta_pulsos
			t += "A porta de verdade está AO CONTRÁRIO do que diz aqui?\nZ ou B: ACERTAR (o relé dá o pulso que falta)."
		else:
			t += "Abriu quando devia fechar? Ligue \"Porta invertida\" no menu\n(ponte H com fim de curso: inverta os fios do motor)."
	else:
		t += "SEM O ARDUINO\n%s\n\n%s\n\nCONFIGURAÇÃO sai" % [ArduinoBridge.status, _relatorio_arduino()]
	_teste_rotulo.text = t


## A porta como o Arduino está usando: a versão do RELÉ (arduino/1_RELE_principal,
## confirma na hora) ou a da PONTE H (o tempo e o fim de curso do menu).
func _texto_ponte() -> String:
	if ArduinoBridge.versao() < 3:
		return "Firmware antigo (versão %d): grave o Arduino da pasta arduino/1_RELE_principal (relé)\nou da arduino/2_PONTE_H (ponte H)" % ArduinoBridge.versao()
	if ArduinoBridge.rele_de_pulso():
		return "Arduino do RELÉ DE PULSO: cada mudança = 1 pulso (um abre, outro fecha)\nligar a máquina não dá pulso; pedido repetido também não"
	if ArduinoBridge.sem_ponte():
		return "Arduino do RELÉ/SERVO (sem ponte H): confirma a porta na hora\n(\"tempo do motor\" e \"fim de curso\" são só da ponte H)"
	var fc := bool(Ajustes.valor("arduino", "porta_fim_de_curso"))
	var t := "Ponte H: anda até o FIM DE CURSO (A3 aberta, A4 fechada)" if fc else \
		"Ponte H: anda %s (\"Porta: tempo do motor\")" % _segundos(int(Ajustes.valor("arduino", "porta_tempo")))
	if ArduinoBridge.ponte != "" and ArduinoBridge.ponte != ArduinoBridge.ponte_pedida():
		t += "\n(mandando ao Arduino...)"
	return t


## Calibração: com a pista vazia, o nível de cada sensor vira o "sem bola".
func _mostrar_calibracao() -> void:
	var t := "CALIBRAR SENSORES\n\n"
	if not ArduinoBridge.completo():
		t += "SEM O ARDUINO\n%s\n\n%s\n\nCONFIGURAÇÃO ou START sai" % [ArduinoBridge.status, _relatorio_arduino()]
	elif ArduinoBridge.calibracao.begins_with("CAL:OK:"):
		var niveis: String = ArduinoBridge.calibracao.substr(7)
		t += "PRONTO! Sem bola cada sensor fica em:\n"
		for i in int(min(5, niveis.length())):
			t += "S%d: %s\n" % [i + 1, "ALTO (aciona em baixo)" if niveis[i] == "H" else "BAIXO (aciona em alto)"]
		t += "\nRole a bola no TESTE DOS SENSORES para conferir.\nCONFIGURAÇÃO ou START sai"
	else:
		t += "Calibrando... deixe a pista VAZIA\n(nenhuma bola na frente dos sensores)"
	_teste_rotulo.text = t


func _mostrar_teste(ultimo: String) -> void:
	var nomes := ["S1 ESQUERDA (Z)", "S2 MEIO-ESQ. (X)", "S3 CENTRO (C)", "S4 MEIO-DIR. (V)", "S5 DIREITA (B)"]
	var ao_vivo: String = ArduinoBridge.sensores
	var txt := "TESTE DOS SENSORES\nrole a bola (ou passe a mão) em cada um\n\n"
	for i in 5:
		var agora := ""
		if ao_vivo.length() == 5:
			agora = "   • BOLA" if ao_vivo[i] == "1" else "   – livre"
		txt += "%s%s:  %d%s\n" % ["▶ " if ["Z", "X", "C", "V", "B"][i] == ultimo else "", nomes[i], _teste_contagem[i], agora]
	if ArduinoBridge.completo():
		txt += "\nSTART (A1): %d\nMOEDEIRO / FICHA (A2): %d\n" % [
			int(ArduinoBridge.botoes["START"]), int(ArduinoBridge.botoes["FICHA"])]
		txt += "\naperte o START: só o número do START sobe\nponha uma ficha: só o da FICHA sobe"
		txt += "\n(se o START faz subir a FICHA, o fio do START está no A2)"
		txt += "\n\nArduino conectado: • aparece enquanto a bola tapa o sensor."
	else:
		txt += "\nSem o Arduino (contando os botões da placa).\n%s" % ArduinoBridge.status
	txt += "\n\nSTART ou CONFIGURAÇÃO para sair"
	_teste_rotulo.text = txt
