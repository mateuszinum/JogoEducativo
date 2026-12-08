extends Node

## Executa as ações pedidas pelo interpretador (C#) respeitando os ticks do jogo.
##
## Protocolo com o InterpretadorServico.cs:
##   C# → executar_com_tick(alvo, metodo, args, linha, categoria, id_execucao)
##   GDScript → interpretador.ConcluirAcao(id_execucao, resultado) ao terminar.
## Cada execução do jogador tem um id próprio; se ela for parada no meio de uma
## espera, a resposta atrasada é ignorada pelo C# e não libera a execução seguinte.
##
## Chamadas sem id (id_execucao = -1, ex.: tutorial via ExecutarComTick) só
## aplicam o tempo de espera e não conversam com o C#.

var interpretador_csharp: Node = null

# ==========================================
# CONFIGURAÇÃO DE DELAYS

const TEMPO_FALHA = 0.4
const COOLDOWN_UNIVERSAL = 0.1
# ==========================================

# 1. AÇÕES VINCULADAS À AGILIDADE (Multiplicam o tempo_tick)
const MULTIPLICADOR_TICK = {
	"atacar": 0.6,
	"mover": 0.1,
	"usar_item_cinto": 0.2,
	"usar_item_mochila": 0.2,
	"comprar": 0.2,
	"venderTudo": 0.2
}

# 2. COOLDOWNS MÍNIMOS DE AÇÕES ESPECÍFICAS (Multiplicam o tempo_tick)
const COOLDOWNS_MINIMOS = {
	"mover": 0.8,
	"escreva": 0.05,

	"nomeInimigo": 0.01,
	"obterVidaInimigo": 0.01,
	"obterPosicaoXInimigo": 0.01,
	"obterPosicaoYInimigo": 0.01,
	"inimigoExiste": 0.01,
	"getTempo": 0.01,
	"getVidaAtual": 0.01,
	"posicaoX": 0.01,
	"posicaoY": 0.01,
	"tesouroX": 0.01,
	"tesouroY": 0.01,
	"podeMover": 0.01,
	"inimigoMaisProximo": 0.01,
	"escanearArea": 0.01
}

# 3. AÇÕES DE TEMPO FIXO (Ignoram os atributos do jogador, em Segundos)
const TEMPO_FIXO_SEGUNDOS = {
	"escapar": 3.5,
	"arena": 2
}

var _ultimo_uso_da_acao: Dictionary = {}

func registrar_interpretador(node: Node):
	interpretador_csharp = node
	_ultimo_uso_da_acao.clear()

func _execucao_ativa(id_execucao: int) -> bool:
	if id_execucao == -1:
		return true
	return is_instance_valid(interpretador_csharp) and interpretador_csharp.ExecucaoAtiva(id_execucao)

func executar_com_tick(alvo: Node, metodo: String, argumentos: Array, linha: int = -1, categoria: String = "", id_execucao: int = -1):
	var tempo_atual_msec = Time.get_ticks_msec()
	var tempo_espera_pre: float = 0.0
	var tempo_espera_pos: float = 0.0

	if TEMPO_FIXO_SEGUNDOS.has(metodo):
		tempo_espera_pos = TEMPO_FIXO_SEGUNDOS[metodo]
	else:
		var peso = MULTIPLICADOR_TICK.get(metodo, 0.0)
		tempo_espera_pos = Atributos.GetTempoTick() * peso
		var multiplicador_cooldown = COOLDOWNS_MINIMOS.get(metodo, COOLDOWN_UNIVERSAL)
		var cooldown_exigido = Atributos.GetTempoTick() * multiplicador_cooldown

		if _ultimo_uso_da_acao.has(metodo):
			var tempo_passado = (tempo_atual_msec - _ultimo_uso_da_acao[metodo]) / 1000.0
			if tempo_passado < cooldown_exigido:
				tempo_espera_pre = cooldown_exigido - tempo_passado

		_ultimo_uso_da_acao[metodo] = tempo_atual_msec + int(tempo_espera_pre * 1000)

	if tempo_espera_pre > 0.0:
		await get_tree().create_timer(tempo_espera_pre, false).timeout

	# A execução pode ter sido parada durante a espera: não age mais no jogo.
	if not _execucao_ativa(id_execucao):
		return

	if linha != -1:
		get_tree().call_group("Terminal", "destacar_linha_execucao", linha, categoria)

	var sucesso = alvo.callv(metodo, argumentos)

	if typeof(sucesso) == TYPE_BOOL and sucesso == false:
		if MULTIPLICADOR_TICK.has(metodo):
			tempo_espera_pos = TEMPO_FALHA * Atributos.GetTempoTick()
			if _ultimo_uso_da_acao.has(metodo):
				_ultimo_uso_da_acao.erase(metodo)

	if tempo_espera_pos > 0.0:
		await get_tree().create_timer(tempo_espera_pos, false).timeout

	if id_execucao != -1 and is_instance_valid(interpretador_csharp):
		interpretador_csharp.ConcluirAcao(id_execucao, sucesso)
