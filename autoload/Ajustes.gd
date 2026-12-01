extends Node

## AJUSTES DO OPERADOR, CRÉDITOS E CONTADORES — gravados na TV Box
## (user://ajustes.cfg). Mudados no MENU DO OPERADOR (botão de configuração).
##
## A MESMA TECNOLOGIA DO STRIKE KIDS: as seções "jogo" e "arduino" têm as
## mesmas chaves e os mesmos valores de fábrica do Strike Kids
## (autoload/Ajustes.gd de lá) — o mesmo Arduino, com o mesmo firmware,
## serve nas duas máquinas, e o que o operador aprendeu num menu vale no
## outro:
##   jogo/modo_livre ............ SIM = sem ficha e sem trava (a bola e o
##                                START começam); NÃO = modo fichas
##   jogo/creditos_por_partida .. fichas por JOGADOR (1 jogador paga isto,
##                                2 pagam o dobro)
##   jogo/fechar_sem_jogar ...... modo fichas: minutos com crédito e sem
##                                ninguém jogar até a trava fechar (0 = nunca)
##   arduino/porta_invertida .... a trava abre quando devia fechar
##   arduino/sensores_invertidos  sensores ligados da direita para a esquerda
##   arduino/porta_tempo ........ ponte H: ms que o motor anda
##   arduino/porta_fim_de_curso . ponte H: tem os micro-switches (A3 / A4)
##
## OS CRÉDITOS NÃO SÃO GRAVADOS: o jogo sempre começa com 0 crédito (um
## crédito que sobrasse de antes abriria a trava assim que o jogo abrisse —
## o relé pulsaria ao ligar). A ficha posta com a TV Box ainda ligando não
## se perde: o Arduino guarda e entrega quando o jogo conecta.

signal mudaram

const ARQUIVO := "user://ajustes.cfg"

## Valores de fábrica (os mesmos do Strike Kids nas chaves em comum).
const PADRAO := {
	"jogo": {
		"modo_livre": true,
		"creditos_por_partida": 1,
		"fechar_sem_jogar": 3,
	},
	"arduino": {
		"porta_invertida": false,
		"sensores_invertidos": false,
		"porta_tempo": 1500,
		"porta_fim_de_curso": false,
	},
	"android": {
		# a INSTALAÇÃO da TV Box (scripts/instalacao.gd) já foi feita: as
		# janelas do Android não aparecem mais sozinhas
		"instalacao_feita": false,
		"instalacao_versao": 0,   # scripts/instalacao.gd VERSAO: subiu = convida de novo uma vez
	},
}

var creditos := 0
var _cfg := ConfigFile.new()
var _salvar_pendente := false


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	# (estragado por um corte de energia: vale a cópia de reserva)
	Guardiao.carregar_seguro(_cfg, ARQUIVO)
	creditos = 0


func valor(secao: String, chave: String):
	return _cfg.get_value(secao, chave, PADRAO.get(secao, {}).get(chave))


func definir(secao: String, chave: String, v) -> void:
	_cfg.set_value(secao, chave, v)
	_salvar()
	emit_signal("mudaram")


func restaurar_padrao() -> void:
	for secao in PADRAO:
		if secao == "android":
			continue   # a instalação da TV Box continua feita
		for chave in PADRAO[secao]:
			_cfg.set_value(secao, chave, PADRAO[secao][chave])
	_salvar()
	emit_signal("mudaram")


## As gravações do mesmo quadro viram uma só (e à prova de corte de energia:
## Guardiao.gravar_seguro).
func _salvar() -> void:
	if not _salvar_pendente:
		_salvar_pendente = true
		call_deferred("_salvar_agora")


func _salvar_agora() -> void:
	if _salvar_pendente:
		_salvar_pendente = false
		Guardiao.gravar_seguro(_cfg, ARQUIVO)


## Fechando o jogo: grava na hora o que estiver pendente.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST:
		_salvar_agora()


# ---------------------------------------------------------------- atalhos
func modo_livre() -> bool:
	return bool(valor("jogo", "modo_livre"))


## Fichas por jogador (menu do operador): 1 jogador paga isto, 2 pagam o dobro.
func fichas_por_jogador() -> int:
	return int(max(1, int(valor("jogo", "creditos_por_partida"))))


## Modo fichas: segundos com crédito e sem ninguém jogar até a trava fechar
## (0 = nunca).
func fechar_sem_jogar() -> float:
	return max(0.0, float(valor("jogo", "fechar_sem_jogar"))) * 60.0


## A INSTALAÇÃO da TV Box já foi feita (no PC: sempre).
func instalacao_feita() -> bool:
	return OS.get_name() != "Android" or bool(valor("android", "instalacao_feita"))


# ---------------------------------------------------------------- créditos
func adicionar_credito() -> void:
	# CRÉDITO SÓ NO MODO FICHAS: no modo livre o moedeiro não conta nada
	if modo_livre():
		return
	creditos += 1
	contar("moedas")
	emit_signal("mudaram")


## Menu do operador: ZERAR CRÉDITOS (fichas de teste, crédito esquecido).
func zerar_creditos() -> void:
	creditos = 0
	emit_signal("mudaram")


## Dá para começar uma partida de 1 jogador? (modo livre: sempre)
func pode_comecar() -> bool:
	return modo_livre() or creditos >= fichas_por_jogador()


## Modo fichas: quantos jogadores as fichas pagam (0, 1 ou 2).
## Modo livre: 2 (quem escolhe é o START / a bola).
func jogadores_pagos() -> int:
	if modo_livre():
		return 2
	return int(min(2, creditos / fichas_por_jogador()))


func gastar_creditos(jogadores: int) -> void:
	if modo_livre():
		return
	creditos = int(max(0, creditos - fichas_por_jogador() * jogadores))
	emit_signal("mudaram")


# ---------------------------------------------------------------- contadores
func contar(chave: String, quanto := 1) -> void:
	_cfg.set_value("contadores", chave, int(_cfg.get_value("contadores", chave, 0)) + quanto)
	_salvar()


func contador(chave: String) -> int:
	return int(_cfg.get_value("contadores", chave, 0))
