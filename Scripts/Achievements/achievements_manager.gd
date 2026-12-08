extends Node

## Conquistas do save atual: { "ID": true }. Ficam guardadas no slot (chave "conquistas")
## e são recarregadas junto com o resto do save.
var achievements_desbloqueados: Dictionary = {}

func unlock_achievement(id: String) -> void:
	if achievements_desbloqueados.has(id) and achievements_desbloqueados[id]:
		return
		
	print("[Steam API] Desbloqueando: ", id)
	achievements_desbloqueados[id] = true
	# Adiado: algumas conquistas disparam no meio de um setter (ex.: morte de inimigo).
	_salvar.call_deferred()

func _salvar() -> void:
	SaveMaster.salvar_dado()

## Troca as conquistas pelas do save carregado (sem salvar de novo).
func carregar(dados: Dictionary) -> void:
	achievements_desbloqueados.clear()
	for id in dados:
		if dados[id]:
			achievements_desbloqueados[str(id)] = true

## Novo jogo / slot zerado.
func limpar() -> void:
	achievements_desbloqueados.clear()
