class_name AssistenteBlocos
extends RefCounted

## Ajuda o jogador a montar blocos do Grimório. O estilo vem do LinguagemDB
## (estilo_bloco), para acompanhar o interpretador de cada idioma:
##
##   "fim"    (português)                "chaves" (AssistenteBlocosChaves)
##       se(condicao):                       se(condicao) {
##           ...                                 ...
##       senao:                              }
##           ...
##       fim se
##
## Regras do estilo "fim":
##   - o cabeçalho termina com ":" na mesma linha do termo;
##   - o "fim se" / "fim enquanto" / "fim funcao" fica sozinho na linha, na MESMA
##     indentação do cabeçalho que ele fecha;
##   - "senao" e "senao se" ficam na indentação do "se" e compartilham o mesmo "fim se".

# ---------------------------------------------------------------------------
# API usada pelo Terminal
# ---------------------------------------------------------------------------

static func _chaves() -> bool:
	return LinguagemDB.perfil().get("estilo_bloco", "chaves") == "chaves"

## Se a linha for cabeçalho de bloco, retorna um Dictionary (vazio caso contrário):
##   tipo: "se" | "senao se" | "senao" | "enquanto" | "funcao"
##   continuacao: true para "senao"/"senao se"
##   fecha: palavra que fecha a estrutura ("fim se"...; "" para continuações)
##   com_condicao, condicao, abre_parenteses, tem_abertura (já tem o ":")
static func analisar_cabecalho(texto: String) -> Dictionary:
	if _chaves():
		return AssistenteBlocosChaves.analisar_cabecalho(texto)
	var perfil = LinguagemDB.perfil()
	var abre: String = perfil["abre_bloco"]
	var t = _sem_comentario(texto).strip_edges()
	var tem_abertura = t.ends_with(abre)
	if tem_abertura:
		t = t.substr(0, t.length() - abre.length()).strip_edges()
	if t == "":
		return {}

	var regex = RegEx.new()
	for estrutura in perfil["estruturas_bloco"]:
		var com_condicao: bool = perfil["estruturas_bloco"][estrutura]
		var palavra = estrutura.replace(" ", "\\s+")
		regex.compile("^" + palavra + ("\\s*\\((.*)\\)$" if com_condicao else "$"))
		var m = regex.search(t)
		if m:
			return {
				"tipo": estrutura,
				"continuacao": perfil["continuacoes"].has(estrutura),
				"fecha": perfil["fecha_estrutura"].get(estrutura, ""),
				"com_condicao": com_condicao,
				"condicao": m.get_string(1).strip_edges() if com_condicao else "",
				"abre_parenteses": texto.find("("),
				"tem_abertura": tem_abertura,
			}

	# Declaração de função: [Vetor de] <tipo> nome(parametros)
	var vetor: String = perfil["palavra_vetor"].replace(" ", "\\s+")
	regex.compile("^(?:" + vetor + "\\s+)?(?:" + "|".join(perfil["tipos_funcao"]) + ")\\s+[A-Za-z_][A-Za-z0-9_]*\\s*\\((.*)\\)$")
	if regex.search(t):
		return {
			"tipo": perfil["palavra_funcao"],
			"continuacao": false,
			"fecha": perfil["fecha_estrutura"].get(perfil["palavra_funcao"], ""),
			"com_condicao": false,
			"condicao": "",
			"abre_parenteses": texto.find("("),
			"tem_abertura": tem_abertura,
		}
	return {}

## True se a linha termina abrindo um bloco (o Terminal usa para indentar a próxima linha).
static func linha_abre_bloco(texto: String) -> bool:
	return _sem_comentario(texto).strip_edges().ends_with(LinguagemDB.perfil()["abre_bloco"])

## True se a linha é um "fim se" / "fim enquanto" / "fim funcao" (sem autocomplete nelas).
static func eh_linha_fim(texto: String) -> bool:
	if _chaves():
		return false
	return _eh_fim(texto)

## Completa o cabeçalho da linha: acrescenta ":" (se faltar), a linha do corpo e o "fim ..."
## alinhado. Para "senao"/"senao se", alinha com o "se" e só cria o "fim se" se ele não existir.
## Cursor: nos parênteses se a condição estiver vazia, senão no corpo.
static func expandir_bloco(ce: CodeEdit, linha: int) -> void:
	if _chaves():
		AssistenteBlocosChaves.expandir_bloco(ce, linha)
		return
	var texto = ce.get_line(linha)
	var info = analisar_cabecalho(texto)
	if info.is_empty():
		return

	var abre: String = LinguagemDB.perfil()["abre_bloco"]
	var ind = indentacao(texto)

	ce.begin_complex_operation()

	# "senao"/"senao se" ficam na indentação do "se" que continuam.
	var linha_se = -1
	if info["continuacao"]:
		linha_se = _linha_do_se(ce, linha)
		if linha_se != -1:
			ind = indentacao(ce.get_line(linha_se))

	# Indentação certa e ":" no fim (antes de um eventual comentário).
	var novo = ind + _com_abertura(texto.strip_edges(), abre)
	if novo != texto:
		ce.set_line(linha, novo)

	var fim_linha = ce.get_line(linha).length()
	if not info["continuacao"]:
		var linha_fim = linha_do_fechamento(ce, linha)
		var fechado = linha_fim != -1 and indentacao(ce.get_line(linha_fim)) == ind
		if not fechado:
			ce.insert_text("\n" + ind + "\t\n" + ind + info["fecha"], linha, fim_linha)
		elif linha_fim == linha + 1:
			ce.insert_text("\n" + ind + "\t", linha, fim_linha)
	elif not _tem_corpo(ce, linha):
		var extra = "\n" + ind + "\t"
		if linha_se != -1 and not bloco_fechado(ce, linha_se):
			extra += "\n" + ind + LinguagemDB.perfil()["fecha_estrutura"][LinguagemDB.perfil()["palavra_se"]]
		ce.insert_text(extra, linha, fim_linha)
	ce.end_complex_operation()

	if info["com_condicao"] and info["condicao"] == "" and info["abre_parenteses"] >= 0:
		_mover_cursor(ce, linha, ce.get_line(linha).find("(") + 1)
	else:
		_ir_para_corpo(ce, linha + 1)

## Trata o Enter. Retorna true se cuidou dele (o chamador deve consumir o evento).
static func ao_pressionar_enter(ce: CodeEdit) -> bool:
	if _chaves():
		return AssistenteBlocosChaves.ao_pressionar_enter(ce)
	if ce.get_caret_count() > 1 or ce.has_selection():
		return false

	var linha = ce.get_caret_line()
	var coluna = ce.get_caret_column()
	var texto = ce.get_line(linha)
	var antes = texto.substr(0, coluna)
	var depois = _sem_comentario(texto.substr(coluna)).strip_edges()
	var abre: String = LinguagemDB.perfil()["abre_bloco"]

	var info = analisar_cabecalho(texto)
	if info.is_empty() or antes.strip_edges() == "":
		return false
	var dentro_parenteses = info["abre_parenteses"] >= 0 and coluna > info["abre_parenteses"] and coluna <= texto.rfind(")")
	if not (depois == "" or depois == abre or dentro_parenteses):
		return false

	var condicao_vazia = info["com_condicao"] and info["condicao"] == ""
	if depois == "" and info["tem_abertura"] and not condicao_vazia:
		if info["continuacao"]:
			if _tem_corpo(ce, linha):
				return false # já tem corpo: quebra de linha normal (o Terminal indenta)
		elif bloco_fechado(ce, linha):
			return false # bloco completo: quebra de linha normal
	expandir_bloco(ce, linha)
	return true

## Chamado depois de qualquer tecla digitada. Quando a linha fica exatamente um "fim ..."
## (ou um "senao"/"senao se" com ":"), alinha com a linha do bloco a que pertence,
## não importa quantos níveis a linha tinha.
static func alinhar_fechamento(ce: CodeEdit) -> void:
	if _chaves():
		AssistenteBlocosChaves.alinhar_fechamento(ce)
		return
	if ce.get_caret_count() > 1:
		return
	var linha = ce.get_caret_line()
	var texto = ce.get_line(linha)
	var alvo = -1
	if _eh_fim(texto):
		alvo = linha_da_abertura(ce, linha)
	else:
		var info = analisar_cabecalho(texto)
		if not info.is_empty() and info["continuacao"] and info["tem_abertura"]:
			alvo = _linha_do_se(ce, linha)
	if alvo == -1:
		return
	var ind = indentacao(ce.get_line(alvo))
	var atual = indentacao(texto)
	if atual == ind:
		return
	var coluna = ce.get_caret_column() # antes do set_line, que já ajusta a coluna
	ce.set_line(linha, ind + texto.strip_edges(true, false))
	ce.set_caret_column(clampi(coluna + ind.length() - atual.length(), 0, ce.get_line(linha).length()))

# ---------------------------------------------------------------------------
# Estrutura dos blocos
# ---------------------------------------------------------------------------

## True se o bloco aberto em `linha_abre` tem um "fim ..." na mesma indentação do cabeçalho.
## Um "fim" de outro bloco (indentação diferente) não conta.
static func bloco_fechado(ce: CodeEdit, linha_abre: int) -> bool:
	var fim = linha_do_fechamento(ce, linha_abre)
	return fim != -1 and indentacao(ce.get_line(fim)) == indentacao(ce.get_line(linha_abre))

## Linha do "fim ..." que casa com o cabeçalho de `linha_abre` (ou -1).
static func linha_do_fechamento(ce: CodeEdit, linha_abre: int) -> int:
	var profundidade = 0
	for l in range(linha_abre + 1, ce.get_line_count()):
		var t = ce.get_line(l)
		if _eh_fim(t):
			if profundidade == 0:
				return l
			profundidade -= 1
		elif _eh_abridor(t):
			profundidade += 1
	return -1

## Linha do cabeçalho de bloco ainda aberto mais próximo acima de `linha` (ou -1).
static func linha_da_abertura(ce: CodeEdit, linha: int) -> int:
	var profundidade = 0
	for l in range(linha - 1, -1, -1):
		var t = ce.get_line(l)
		if _eh_fim(t):
			profundidade += 1
		elif _eh_abridor(t):
			if profundidade == 0:
				return l
			profundidade -= 1
	return -1

## Linha do "se" ao qual um "senao"/"senao se" na `linha` pertence (ou -1).
static func _linha_do_se(ce: CodeEdit, linha: int) -> int:
	var abertura = linha_da_abertura(ce, linha)
	if abertura != -1 and analisar_cabecalho(ce.get_line(abertura)).get("tipo", "") == LinguagemDB.perfil()["palavra_se"]:
		return abertura
	return -1

static func _eh_fim(texto: String) -> bool:
	var t = _sem_comentario(texto).strip_edges()
	return t != "" and LinguagemDB.perfil()["fecha_estrutura"].values().has(t)

static func _eh_abridor(texto: String) -> bool:
	var info = analisar_cabecalho(texto)
	return not info.is_empty() and info["fecha"] != ""

## O cabeçalho da linha já tem pelo menos uma linha de corpo (mais indentada) logo abaixo?
static func _tem_corpo(ce: CodeEdit, linha: int) -> bool:
	if linha + 1 >= ce.get_line_count():
		return false
	var proxima = ce.get_line(linha + 1)
	return proxima.strip_edges() != "" and not _eh_fim(proxima) \
		and indentacao(proxima).length() > indentacao(ce.get_line(linha)).length()

# ---------------------------------------------------------------------------
# Utilitários
# ---------------------------------------------------------------------------

## Acrescenta o ":" ao fim do código da linha (antes de um comentário, se houver).
static func _com_abertura(texto: String, abre: String) -> String:
	var codigo = _sem_comentario(texto)
	var comentario = texto.substr(codigo.length())
	codigo = codigo.rstrip(" \t")
	if not codigo.ends_with(abre):
		codigo += abre
	return codigo + ((" " + comentario) if comentario != "" else "")

static func indentacao(texto: String) -> String:
	var ind = ""
	for ch in texto:
		if ch == "\t" or ch == " ":
			ind += ch
		else:
			break
	return ind

static func _sem_comentario(texto: String) -> String:
	var em_string = false
	for i in texto.length():
		var ch = texto[i]
		if ch == "\"":
			em_string = not em_string
		elif ch == "#" and not em_string:
			return texto.substr(0, i)
	return texto

static func _ir_para_corpo(ce: CodeEdit, linha: int) -> void:
	if linha >= ce.get_line_count():
		return
	_mover_cursor(ce, linha, ce.get_line(linha).length())

static func _mover_cursor(ce: CodeEdit, linha: int, coluna: int) -> void:
	ce.set_caret_line(linha)
	ce.set_caret_column(coluna)
