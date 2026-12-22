extends Node

## A TRAVA (CANCELA) DAS BOLAS, AS FICHAS E OS AVISOS — A REGRA NUM LUGAR SÓ.
## É o mesmo sistema do Strike Kids (lá em scripts/principal.gd,
## _porta_da_espera): o mesmo Arduino, o mesmo firmware, a mesma regra.
##
##   MODO LIVRE (menu do operador: "Modo livre" = SIM, o de fábrica):
##       sem ficha e sem trava - a cancela fica SEMPRE ABERTA, e a BOLA é o
##       START (a bola rolada no menu abre a escolha de 1 ou 2 jogadores,
##       como o botão START).
##   MODO FICHAS ("Modo livre" = NÃO):
##       sem ficha a cancela fica FECHADA e a tela pede INSIRA FICHA;
##       a FICHA ABRE a cancela (a bola desce) e a BOLA (ou o START) começa;
##       a cancela fica aberta a partida inteira;
##       fim da partida: FECHA (com ficha sobrando, continua aberta);
##       crédito parado e ninguém jogando: FECHA depois de "Fechar a trava
##       sem jogar" (menu, 3 min de fábrica); outra ficha, o START ou
##       qualquer botão abrem de novo - o crédito continua guardado.
##
## Aqui o jogo só DIZ como quer a cancela (ArduinoBridge.porta), a cada
## quadro; a ponte só manda ao Arduino quando o pedido MUDA e fica firme, e
## o Arduino só dá pulso no relé quando a posição pedida é diferente da que
## ele tem. NA ABERTURA A TRAVA NÃO MEXE: a primeira decisão é no menu, com
## o jogo pronto (ligar a máquina não dá pulso).
##
## A FICHA vem do moedeiro ligado no Arduino (A2) - conta em QUALQUER tela
## (menu, demo, partida, menu do operador). No PC, a tecla 6.
##
## OS AVISOS NA TELA (uma faixa por cima de qualquer tela, sem mexer nas
## telas): "INSIRA FICHA", "CRÉDITOS: N" e o aviso da janela do Android do
## Arduino. No modo livre, nada aparece.
##
## A INSTALAÇÃO DA TV BOX (scripts/instalacao.gd, a do Strike Kids sem a
## câmera) começa daqui: na primeira vez que o menu aparece, o convite
## "PRIMEIRA INSTALAÇÃO: aperte OK no controle remoto"; depois, só pelo menu
## do operador ("> INSTALAÇÃO").

signal mudou
## entrou uma ficha (o crédito já foi contado)
signal ficha_entrou

const CENA_ABERTURA := "res://scene/abertura.tscn"
const CENA_MENU := "res://scene/Main Menu.tscn"
const FONTE := "res://fonts/painel_arcade.ttf"
const SOM_FICHA := "res://songs/coin.wav"
const SCRIPT_INSTALACAO := "res://scripts/instalacao.gd"
## "INSIRA FICHA" (START ou bola sem crédito): no máximo um a cada 1,5 s.
const PEDIR_FICHA_MS := 1500
## Outra bola (não a mesma passando por dois sensores) só depois disto.
const OUTRA_BOLA_MS := 1500

## Uma partida de verdade está em andamento (a demonstração não conta).
var em_partida := false
## O TESTE DA PORTA do menu do operador está mexendo na trava: a regra espera.
var em_teste := false
## Modo fichas: o crédito ficou parado tempo demais e a trava fechou.
var dormiu := false

var _espera_paga := 0.0
## a partida começou no menu: a pista já apareceu? (e há quanto tempo não)
var _viu_a_pista := false
var _sem_pista := 0.0
const SEM_PISTA_S := 30.0
var _decidiu := false
var _pediu_ms := -100000
var _relogio_ms := 0

var _camada: CanvasLayer
var _camada_alta: CanvasLayer
var _android_fundo: ColorRect
var _faixa: Label
var _grande: Label
var _android: Label
var _grande_ate := 0
var _credito_ate := 0
var _texto_da_faixa := ""
var _som: AudioStreamPlayer
var _instalacao: Node
var _instalacao_conferida := false
var _instalar_no_menu := false


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	_relogio_ms = Time.get_ticks_msec()
	_montar_avisos()
	ArduinoBridge.connect("ficha", self, "_ficha")
	ArduinoBridge.connect("janela_android", self, "aviso_android")
	Ajustes.connect("mudaram", self, "_ajustes_mudaram")


# ================================================================ a regra
## Como a trava deve estar AGORA.
func quer_aberta() -> bool:
	if Ajustes.modo_livre() or em_partida:
		return true
	return Ajustes.pode_comecar() and not dormiu


func _process(_delta: float) -> void:
	var agora := Time.get_ticks_msec()
	var real := float(agora - _relogio_ms) / 1000.0
	_relogio_ms = agora
	var cena: Node = get_tree().current_scene
	if cena == null:
		return   # (no meio de uma troca de tela)
	var na_abertura := cena.filename == CENA_ABERTURA
	# a partida acabou de qualquer jeito (voltou ao menu, à abertura...). A
	# partida COMEÇA no menu (o START confirma os jogadores e a pista entra
	# por baixo da cortina): só conta como "voltou" depois de a pista ter
	# aparecido - ou se a pista nunca veio (a troca de tela falhou).
	if em_partida:
		if not (na_abertura or cena.filename == CENA_MENU):
			_viu_a_pista = true
			_sem_pista = 0.0
		else:
			_sem_pista += real
			if _viu_a_pista or _sem_pista > SEM_PISTA_S:
				em_partida = false
				emit_signal("mudou")
	# a janela de permissão do Arduino só aparece sozinha fora da partida
	ArduinoBridge.na_espera(not em_partida and not na_abertura)
	if not em_teste and (_decidiu or not na_abertura):
		_contar_espera_paga(real)
		_decidiu = true
		ArduinoBridge.porta(quer_aberta())
	if cena.filename == CENA_MENU:
		_instalacao_no_menu()
	_atualizar_avisos(agora, cena, na_abertura)


## MODO FICHAS com crédito e ninguém jogando: conta o tempo e, passado o do
## menu do operador, fecha a trava (o crédito fica).
func _contar_espera_paga(real: float) -> void:
	if Ajustes.modo_livre() or em_partida or not Ajustes.pode_comecar():
		_espera_paga = 0.0
		dormiu = false
		return
	if dormiu:
		return
	var limite := Ajustes.fechar_sem_jogar()
	if limite <= 0.0:
		return
	_espera_paga += real
	if _espera_paga >= limite:
		dormiu = true
		emit_signal("mudou")


## Ficha, START, bola ou qualquer botão: a espera recomeça e a trava que
## tinha fechado de tanto esperar abre de novo (se há crédito).
func acordar() -> void:
	_espera_paga = 0.0
	if dormiu:
		dormiu = false
		emit_signal("mudou")


## A partida começou: os créditos dos jogadores são gastos e a trava fica
## aberta até o fim (modo livre: nada é gasto).
func comecar_partida(jogadores: int) -> void:
	Ajustes.gastar_creditos(int(clamp(jogadores, 1, 2)))
	Ajustes.contar("partidas")
	acordar()
	em_partida = true
	_viu_a_pista = false
	_sem_pista = 0.0
	_credito_ate = 0
	emit_signal("mudou")


## Fim da partida: no modo fichas a trava FECHA (as bolas da última jogada
## voltam e ficam), a não ser que sobre ficha; no modo livre fica aberta.
func fim_da_partida() -> void:
	if not em_partida:
		return
	em_partida = false
	acordar()
	emit_signal("mudou")


## Quantos jogadores podem começar agora: 2 no modo livre; no modo fichas, o
## que as fichas pagam (0, 1 ou 2).
func jogadores_pagos() -> int:
	return Ajustes.jogadores_pagos()


## START ou bola sem crédito: "INSIRA FICHA" na tela (no máximo um a cada
## 1,5 s - START em rajada ou a bola passando por dois sensores).
func pedir_ficha() -> void:
	var agora := Time.get_ticks_msec()
	if agora - _pediu_ms < PEDIR_FICHA_MS:
		return
	_pediu_ms = agora
	avisar("INSIRA FICHA", 1.4)
	ArduinoBridge.send_led("MISS")


# ================================================================ a instalação
## (no menu) A primeira vez que o jogo abre na TV Box: o convite da
## instalação. Já está tudo permitido (preparado pelo PC ou pelo adb da
## própria TV)? Fica feita em silêncio. O operador pediu no menu: sem convite.
func _instalacao_no_menu() -> void:
	if _instalar_no_menu:
		_instalar_no_menu = false
		instalar(true)
		return
	if _instalacao_conferida:
		return
	_instalacao_conferida = true
	var roteiro = load(SCRIPT_INSTALACAO)
	if not roteiro.falta():
		return
	var p: Object = ArduinoBridge.plugin()
	# (sem has_method: o plugin Android só atende call() - ver instalacao.gd)
	if p != null and not bool(p.call("abre_ao_ligar_ligado")):
		# a TV foi devolvida no menu do operador: nada de convite
		roteiro.marcar_feita()
		return
	if roteiro.nada_falta():
		roteiro.marcar_feita()
	else:
		instalar(false)


## Roda a instalação (uma janela do Android por vez, com o aviso na tela).
func instalar(forcado := false) -> void:
	if _instalacao != null and is_instance_valid(_instalacao):
		return
	_instalacao = Node.new()
	_instalacao.name = "Instalacao"
	_instalacao.set_script(load(SCRIPT_INSTALACAO))
	_instalacao.hud = self
	_instalacao.forcado = forcado
	add_child(_instalacao)


## O menu do operador pediu a instalação: roda assim que o menu do jogo voltar.
func instalar_no_menu() -> void:
	_instalar_no_menu = true


# ================================================================ as fichas
## A ficha do moedeiro (Arduino). No modo livre a ficha é ignorada.
func _ficha() -> void:
	if Ajustes.modo_livre():
		return
	Ajustes.adicionar_credito()
	acordar()
	_tocar_ficha()
	_credito_ate = Time.get_ticks_msec() + 4000
	emit_signal("ficha_entrou")
	emit_signal("mudou")


## A ficha pelo teclado do PC (tecla 6) e a atividade de qualquer botão.
func _input(event: InputEvent) -> void:
	if ArcadeControls.eh_credito(event):
		_ficha()
		return
	if not Ajustes.modo_livre() and ArcadeControls.eh_atividade(event):
		acordar()


func _tocar_ficha() -> void:
	if _som == null:
		_som = AudioStreamPlayer.new()
		_som.name = "SomDaFicha"
		_som.bus = "Master"
		add_child(_som)
		var s = GameConfig.precarregados.get(SOM_FICHA)
		if s == null and ResourceLoader.exists(SOM_FICHA):
			s = load(SOM_FICHA)
		_som.stream = s
	if _som.stream != null:
		_som.stop()
		_som.play()


func _ajustes_mudaram() -> void:
	# trocou o modo ou zerou os créditos no menu do operador: vale na hora
	_espera_paga = 0.0
	dormiu = false
	emit_signal("mudou")


# ================================================================ os avisos
func _montar_avisos() -> void:
	_camada = CanvasLayer.new()
	_camada.name = "AvisosDaTrava"
	_camada.layer = 124   # por cima das telas e dos modais; abaixo da cortina (126)
	add_child(_camada)
	# os avisos que somem sozinhos ficam por cima de tudo (até da escolha de
	# jogadores do menu, que é a camada 1000)
	_camada_alta = CanvasLayer.new()
	_camada_alta.name = "AvisosPorCima"
	_camada_alta.layer = 1100
	add_child(_camada_alta)
	var fonte = load(FONTE) if ResourceLoader.exists(FONTE) else null
	# a faixa de cima: INSIRA FICHA / CRÉDITOS
	_faixa = _rotulo(_camada, fonte, Vector2(0, 14), 36, Color(1.0, 0.86, 0.2))
	# o aviso grande, no meio da tela (INSIRA FICHA ao apertar o START sem ficha)
	_grande = _rotulo(_camada_alta, fonte, Vector2(0, 640), 84, Color(1.0, 0.25, 0.2))
	_grande.rect_size.y = 240
	_grande.autowrap = true
	# a dica antes de uma janela do Android (permissão do Arduino, instalação),
	# num quadro escuro para ler por cima de qualquer tela
	_android_fundo = ColorRect.new()
	_android_fundo.color = Color(0.015, 0.025, 0.05, 0.9)
	_android_fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_android_fundo.rect_position = Vector2(20, 500)
	_android_fundo.rect_size = Vector2(Tela.TAMANHO.x - 40, 460)
	_android_fundo.visible = false
	_camada_alta.add_child(_android_fundo)
	_android = _rotulo(_camada_alta, fonte, Vector2(50, 520), 28, Color(0.55, 0.92, 1.0))
	_android.rect_size = Vector2(Tela.TAMANHO.x - 100, 420)
	_android.autowrap = true
	for l in [_faixa, _grande, _android]:
		l.visible = false


func _rotulo(camada: CanvasLayer, fonte, pos: Vector2, tamanho: int, cor: Color) -> Label:
	var l := Label.new()
	l.rect_position = pos
	l.rect_size = Vector2(Tela.TAMANHO.x, tamanho * 1.7)
	l.align = Label.ALIGN_CENTER
	l.valign = Label.VALIGN_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if fonte != null:
		Compat.fonte(l, fonte)
	Compat.tamanho(l, tamanho)
	l.add_color_override("font_color", cor)
	l.add_color_override("font_outline_modulate", Color.black)
	Compat.contorno(l, 10)
	camada.add_child(l)
	return l


## Um aviso grande no meio da tela por alguns segundos.
func avisar(texto: String, segundos := 1.6) -> void:
	_grande.text = texto
	_grande.visible = true
	_grande_ate = Time.get_ticks_msec() + int(segundos * 1000.0)


## O aviso antes de uma janela do Android (permissão USB do Arduino, os
## passos da instalação): o que tocar nela ("" = some).
func aviso_android(texto: String) -> void:
	_android.text = texto
	_android.visible = texto != ""
	_android_fundo.visible = texto != ""


## O que a faixa de cima diz agora ("" = nada).
func texto_da_faixa(na_abertura := false, no_operador := false) -> String:
	# (o menu do operador já mostra o modo e os créditos)
	if Ajustes.modo_livre() or na_abertura or no_operador:
		return ""
	var n := Ajustes.creditos
	if em_partida:
		# na partida só aparece quando entra ficha (some sozinho)
		return ("CRÉDITOS: %d" % n) if Time.get_ticks_msec() < _credito_ate else ""
	if not Ajustes.pode_comecar():
		var falta := Ajustes.fichas_por_jogador() - n
		if n > 0:
			return "CRÉDITOS: %d  ·  FALTA %d FICHA%s" % [n, falta, "" if falta == 1 else "S"]
		return "INSIRA FICHA"
	if dormiu:
		return "CRÉDITOS: %d  ·  APERTE START" % n
	return "CRÉDITOS: %d  ·  ROLE A BOLA OU APERTE START" % n


func _atualizar_avisos(agora: int, cena: Node, na_abertura: bool) -> void:
	if _grande.visible and agora >= _grande_ate:
		_grande.visible = false
	var t := texto_da_faixa(na_abertura, cena.name == "Operador" or cena.filename == ArcadeControls.CENA_CONFIGURACAO)
	if t != _texto_da_faixa:
		_texto_da_faixa = t
		_faixa.text = t
		_faixa.visible = t != ""
	if _faixa.visible:
		# "INSIRA FICHA" pisca devagar; o resto fica firme
		var pisca := t == "INSIRA FICHA" and (agora / 600) % 2 == 1
		_faixa.modulate.a = 0.35 if pisca else 1.0
