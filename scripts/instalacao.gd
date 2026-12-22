extends Node

## INSTALAÇÃO DA TV BOX - UMA VEZ SÓ, COM ALGUÉM APERTANDO OK.
## É a instalação do Strike Kids (scripts/instalacao.gd de lá), o jeito que
## funciona na TV Box - a única diferença é que aqui NÃO TEM CÂMERA.
##
## Na primeira vez que o jogo abre na TV Box aparece o convite "PRIMEIRA
## INSTALAÇÃO: aperte OK no controle remoto". Com o OK, uma janela do Android
## por vez, cada uma com o aviso na tela do que tocar:
##   1. SOBREPOR A OUTROS APPS (Android 10+, se a TV tiver a página): o jogo
##      abre ao ligar mesmo sem ser a tela inicial;
##   2. TELA INICIAL: DRAGON BOWLING + SEMPRE - o Android abre a tela inicial
##      SEMPRE (ao ligar na tomada, ao voltar da espera, a cada HOME e se o
##      jogo cair) e nunca a bloqueia, em nenhuma TV Box;
##   3. ABRIR AO LIGAR E ARDUINO (acessibilidade): o serviço "Dragon Bowling:
##      abrir ao ligar e Arduino" - o Android o liga a cada vez que a TV liga,
##      mesmo nas TV Boxes que não avisam "ligou" aos apps (nelas nem os apps
##      de auto start abrem nada): ele abre o jogo, traz o jogo de volta
##      quando a tela da TV aparece e aceita a janela do USB;
##   4. ARDUINO no USB (SÓ NO MODO FICHAS: no modo livre a Zero Delay basta e
##      nada é pedido): "USAR POR PADRÃO" (Sempre). Fica por último: com o
##      serviço do passo 3 ligado, ele mesmo aperta o OK da janela do USB.
## Os passos 2 e 3 são os dois caminhos que o Android não bloqueia: com os
## dois, o jogo abre sempre. Eles esperam o OK do controle antes de abrir a
## tela do Android (para dar tempo de ler o que fazer nela).
## O que já está permitido é pulado. O CONVITE APARECE UMA VEZ SÓ (por
## versão da instalação): fica guardado assim que aparece, feito ou não - o
## cliente nunca vê o convite de novo. Para rodar de novo: menu do operador,
## "> ABRIR O JOGO AO LIGAR (instalação)".
## Ninguém apertou OK em CONVITE_S (a TV Box já está no cliente, sem
## controle), ou alguém começou a jogar: o convite some e nenhuma janela do
## Android abre - o jogo segue normal.
##
## TV SEM A CAIXA "SEMPRE" (pergunta do Arduino toda vez que liga): o serviço
## "Dragon Bowling: abrir ao ligar e Arduino" (acessibilidade) aperta OK
## sozinho. O PREPARAR_TV.bat e o próprio jogo (pelo adb da TV, com a
## Depuração USB ligada) ligam o serviço; à mão, é o item "> ARDUINO
## AUTOMÁTICO" do menu do operador.
##
## SEM .tscn: a Trava cria este nó (Trava.instalar) e mostra os avisos.

signal acabou

const PASSOS := ["sobrepor", "inicio", "auto_ok", "arduino"]
## a instalação mudou: a TV que já tinha feito convida de novo UMA vez (o
## que já está feito é pulado). 2: a tela inicial e o serviço de abrir ao
## ligar; 3: o Arduino só no modo fichas, por último
const VERSAO := 4
## (4) os passos COM_OK não ficam mais esperando só o OK do controle remoto:
## abrem sozinhos depois deste tempo de leitura (antes, sem o OK em 90 s,
## eram pulados em silêncio - a TV ficava sem a tela inicial e sem o serviço)
const ESPERA_LER_S := 8.0
## os passos que esperam o OK do controle antes de abrir a tela do Android
const COM_OK := ["inicio", "auto_ok"]
const CONVITE_S := 120.0
const ESPERA_ARDUINO_S := 25.0
const JANELA_MAX_S := 90.0
const DICAS := {
	"arduino": "4/4  ARDUINO (MODO FICHAS): MARQUE \"USAR POR PADRÃO\" (SEMPRE) E ESCOLHA OK\n(O OK NÃO RESPONDE? USE AS SETAS DO CONTROLE ATÉ O OK)\nFICA SALVO: O ARDUINO NUNCA MAIS PERGUNTA, NEM DEPOIS DE DESLIGAR",
	"arduino_conectar": "4/4  ARDUINO (MODO FICHAS): CONECTE O CABO USB DO ARDUINO NA TV BOX\n(NA JANELA QUE APARECER MARQUE \"USAR POR PADRÃO\" E OK)",
	"sobrepor": "1/4  LIGUE \"PERMITIR SOBREPOR A OUTROS APPS\" PARA O DRAGON BOWLING\nE APERTE VOLTAR: ASSIM O JOGO ABRE SOZINHO TODA VEZ QUE A TV BOX LIGA",
	"inicio": "2/4  TELA INICIAL (A TV BOX LIGA DIRETO NO JOGO)\nNA JANELA ESCOLHA DRAGON BOWLING E TOQUE EM SEMPRE.\nABRIU A PÁGINA DE OUTRO APP? TOQUE EM \"LIMPAR PADRÕES\",\nAPERTE HOME E ESCOLHA DRAGON BOWLING > SEMPRE",
	"auto_ok": "3/4  ABRIR AO LIGAR E ARDUINO DIRETO\nNA TELA DO ANDROID LIGUE\n\"DRAGON BOWLING: ABRIR AO LIGAR E ARDUINO\",\nCONFIRME (OK / PERMITIR) E APERTE VOLTAR",
}

## quem mostra os avisos na tela (a Trava: aviso_android(texto))
var hud: Node
var forcado := false            # o operador pediu (menu): sem o convite
var _plugin: Object
var _fase := "convite"          # convite | dica | janela | pausa | fim
var _passo := -1
var _t := 0.0
var _relogio_ms := 0
var _saiu_da_frente := false
var _ok_passo := false          # os passos COM_OK: o OK do controle chegou


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	_relogio_ms = Time.get_ticks_msec()
	_plugin = ArduinoBridge.plugin()
	# UMA VEZ SÓ: guardado já (o convite não volta a cada vez que o jogo abre)
	marcar_feita()
	if forcado:
		_proximo()
	else:
		_aviso("INSTALAÇÃO DO DRAGON BOWLING (UMA VEZ SÓ)\nA TV AINDA NÃO ABRE O JOGO SOZINHA AO LIGAR.\nAPERTE OK NO CONTROLE REMOTO DA TV BOX PARA CONFIGURAR\n(O START DA MÁQUINA NÃO SERVE AQUI)")


## Falta a instalação nesta TV Box? (só no Android)
##  - a versão da instalação subiu (convida UMA vez), ou
##  - a TV AINDA NÃO ABRE O JOGO SOZINHA: o jogo não é a tela inicial e o
##    serviço "abrir ao ligar e Arduino" está desligado. Aí o convite volta a
##    cada vez que o jogo abre (uma vez por abertura, no menu), até um dos
##    dois estar ligado - antes ele aparecia uma vez só e, se alguém apertasse
##    o START da máquina ou ninguém apertasse o OK do controle, a TV ficava
##    sem configuração para sempre. Com um dos dois ligado (ou a TV devolvida
##    no menu do operador), nunca mais aparece.
static func falta() -> bool:
	if OS.get_name() != "Android":
		return false
	if int(Ajustes.valor("android", "instalacao_versao")) < VERSAO:
		return true
	return not abre_sozinho()


## A TV abre o jogo sozinha ao ligar? (o jogo é a tela inicial, ou o serviço
## de abrir ao ligar está ligado; a TV devolvida conta como "sim": ali o
## operador escolheu que o jogo NÃO abra sozinho)
## ATENÇÃO (Godot 3): o plugin Android (DragonSerial, um singleton JNI) só
## atende call() - has_method() responde SEMPRE false para os métodos dele.
## Por isso o plugin é chamado direto, sem has_method (o APK sempre traz
## todos os métodos). Antes, com has_method, a instalação achava que não
## havia nada a configurar e se marcava feita sem perguntar nada.
static func abre_sozinho() -> bool:
	var plugin: Object = ArduinoBridge.plugin()
	if plugin == null:
		return true
	if not bool(plugin.call("abre_ao_ligar_ligado")):
		return true
	if str(plugin.call("tela_inicial")) == "jogo":
		return true
	return bool(plugin.call("auto_ok_ligado"))


## Já está tudo permitido (preparado pelo PC ou pelo adb da própria TV)?
## Então a instalação nem convida: fica feita, em silêncio.
static func nada_falta() -> bool:
	var plugin: Object = ArduinoBridge.plugin()
	for p in PASSOS:
		if _precisa_com(p, plugin):
			return false
	return true


## Guarda que a instalação está feita (sem convidar).
static func marcar_feita() -> void:
	Ajustes.definir("android", "instalacao_feita", true)
	Ajustes.definir("android", "instalacao_versao", VERSAO)


func _aviso(texto: String) -> void:
	if hud != null and is_instance_valid(hud):
		hud.aviso_android(texto)


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if _fase == "dica" and _passo >= 0 and PASSOS[_passo] in COM_OK:
		# OK do controle remoto, ou START / BOLINHA (centro) da máquina
		var ok := event is InputEventKey and (event as InputEventKey).scancode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
		if not ok:
			ok = ArcadeControls.eh_start(event) or ArcadeControls.tecla_jogada(event) == "C"
		if ok:
			get_tree().set_input_as_handled()
			_ok_passo = true
		return
	if _fase != "convite":
		return
	# só o controle remoto ou um teclado (quem pode responder às janelas
	# do Android) - a bola e o START da máquina seguem para o jogo
	if event is InputEventKey and (event as InputEventKey).scancode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_tree().set_input_as_handled()
		_proximo()


func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_WM_FOCUS_OUT or what == MainLoop.NOTIFICATION_APP_PAUSED:
		_saiu_da_frente = true
	elif (what == MainLoop.NOTIFICATION_WM_FOCUS_IN or what == MainLoop.NOTIFICATION_APP_RESUMED) \
			and _fase == "janela" and _saiu_da_frente:
		# a janela do Android fechou: o próximo passo, depois de um respiro
		_fase = "pausa"
		_t = 0.0


func _process(_delta: float) -> void:
	# (tempo de relógio: uma janela do Android pausa o jogo)
	var agora := Time.get_ticks_msec()
	_t += float(agora - _relogio_ms) / 1000.0
	_relogio_ms = agora
	match _fase:
		"convite":
			# ninguém aqui, ou alguém começou a jogar: nada de janela do
			# Android (tenta na próxima vez que o jogo abrir)
			if _t > CONVITE_S or Trava.em_partida:
				_acabar(false)
		"dica":
			if PASSOS[_passo] == "arduino" and not ArduinoBridge.sem_permissao():
				if ArduinoBridge.connected or _t > ESPERA_ARDUINO_S:
					_proximo()   # conectou (ou ninguém conectou o cabo): segue
				return
			if PASSOS[_passo] in COM_OK:
				# o texto fica ESPERA_LER_S (para ler o que fazer na tela do
				# Android) e a tela abre sozinha; o OK / START abre antes
				if _ok_passo or _t > ESPERA_LER_S:
					_abrir_janela()
				return
			if _t > 1.4:
				_abrir_janela()
		"janela":
			# (a janela do Arduino tem o próprio aviso, da ponte)
			if _t > JANELA_MAX_S or (_t > 4.0 and not _saiu_da_frente):
				_proximo()
		"pausa":
			if _t > 1.0:
				_proximo()


func _proximo() -> void:
	while true:
		_passo += 1
		if _passo >= PASSOS.size():
			_aviso("PRONTO! A TV BOX ESTÁ INSTALADA\nO JOGO ABRE SOZINHO AO LIGAR E NÃO PERGUNTA MAIS NADA")
			_fase = "fim"
			get_tree().create_timer(4.0, true).connect("timeout", self, "_acabar", [true])
			return
		if _precisa_com(PASSOS[_passo], _plugin):
			break
	_fase = "dica"
	_t = 0.0
	_saiu_da_frente = false
	_ok_passo = false
	var p: String = PASSOS[_passo]
	if p == "arduino" and not ArduinoBridge.sem_permissao():
		_aviso(DICAS["arduino_conectar"])
	elif p in COM_OK:
		_aviso(DICAS[p] + "\n(ABRE SOZINHO EM %d s - OU APERTE OK / START)" % int(ESPERA_LER_S))
	else:
		_aviso(DICAS[p])


static func _precisa_com(p: String, plugin: Object) -> bool:
	match p:
		"arduino":
			# só no modo fichas: no modo livre a Zero Delay basta
			return not Ajustes.modo_livre() and ArduinoBridge.tem_plugin() and not ArduinoBridge.connected
		"sobrepor":
			return plugin != null and "sobrepor" in str(plugin.call("falta_ao_ligar"))
		"inicio":
			return plugin != null and str(plugin.call("tela_inicial")) != "jogo"
		"auto_ok":
			return plugin != null and not bool(plugin.call("auto_ok_ligado"))
	return false


func _abrir_janela() -> void:
	_fase = "janela"
	_t = 0.0
	match PASSOS[_passo]:
		"arduino":
			ArduinoBridge.pedir_permissao_agora()
		"sobrepor":
			if str(_plugin.call("pedir_sobrepor")) == "":
				_proximo()   # a TV não tem essa página
		"inicio":
			var r := str(_plugin.call("escolher_tela_inicial"))
			if r == "" or r == "ja":
				_proximo()   # já é o jogo (ou a TV não abriu nada)
		"auto_ok":
			if str(_plugin.call("pedir_auto_ok")) == "":
				_proximo()   # a TV não tem a página


func _acabar(feita: bool) -> void:
	if _fase == "acabou":
		return
	if feita:
		marcar_feita()
	_aviso("")
	_fase = "acabou"
	emit_signal("acabou")
	queue_free()
