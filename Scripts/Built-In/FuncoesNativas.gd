extends Node

const ALCANCE_MAXIMO : float = 175.0

var _cache_inimigo_proximo: String = ""
var _cache_pode_mover: Dictionary = {
	"cima": false, "baixo": false, "esquerda": false, "direita": false
}
var _coordenada_logica_atual := Vector2i(0, 0)
var _posicao_inicializada := false

var _cache_tesouro_pos := Vector2i(-1, -1)

func _physics_process(_delta: float) -> void:
	var tree = get_tree()
	var player = tree.get_first_node_in_group("Player")
	var tile_map = tree.get_first_node_in_group("Mapa")
	var inimigos = tree.get_nodes_in_group("Enemy")
	var bau = tree.get_first_node_in_group("Tesouro")
	
	if player and tile_map and player.is_inside_tree():
		if not _posicao_inicializada:
			_coordenada_logica_atual = tile_map.local_to_map(player.global_position)
			_posicao_inicializada = true
		
		var direcoes_vetores = {
			"cima": Vector2i(0, -1), "baixo": Vector2i(0, 1),
			"esquerda": Vector2i(-1, 0), "direita": Vector2i(1, 0)
		}
		for dir_nome in direcoes_vetores:
			var coord_destino = _coordenada_logica_atual + direcoes_vetores[dir_nome]
			var tem_chao = tile_map.get_cell_source_id(0, coord_destino) != -1
			var sem_obstaculo = tile_map.get_cell_source_id(1, coord_destino) == -1
			_cache_pode_mover[dir_nome] = tem_chao and sem_obstaculo

		var nome_mais_perto = ""
		var menor_distancia = INF
		
		for inimigo in inimigos:
			if is_instance_valid(inimigo):
				var dist = player.global_position.distance_to(inimigo.global_position)
				if dist < menor_distancia and dist <= ALCANCE_MAXIMO:
					menor_distancia = dist
					nome_mais_perto = inimigo.name
		
		_cache_inimigo_proximo = nome_mais_perto
		
		if bau:
			_cache_tesouro_pos = tile_map.local_to_map(bau.global_position)
		else:
			_cache_tesouro_pos = Vector2i(-1, -1)

func jogoEstaPronto() -> bool:
	return _posicao_inicializada

# ==============================================================================
# PORTAS DE ENTRADA DO C# (API GATEWAY)
# ==============================================================================

#Jogador

func mover(direcao: String) -> bool:
	return Jogador.mover_via_codigo(direcao)

func atacar(alvo: String, tipo: String) -> bool:
	return Jogador.atacar(alvo, tipo)

func podeMover(direcao: String) -> bool:
	var dir_limpa = direcao.to_lower().strip_edges() 
	var resultado = false
	
	if _cache_pode_mover.has(dir_limpa): 
		resultado = _cache_pode_mover[dir_limpa] 
	
	return resultado
	
func getVidaAtual() -> int:
	return Jogador.getVidaAtual()
	
func posicaoX() -> int:
	return _coordenada_logica_atual.x

func posicaoY() -> int:
	return _coordenada_logica_atual.y


#Partida

func escapar():
	Partida.escapar()

func arena(nome_arena: String):
	Partida.arena(nome_arena)

func getTempo() -> int:
	return Partida.getTempo()

func tesouroX() -> int:
	return _cache_tesouro_pos.x

func tesouroY() -> int:
	return _cache_tesouro_pos.y


#Inimigo

func inimigoMaisProximo() -> String:
	return _cache_inimigo_proximo
	
func inimigoExiste(alvo_id: String) -> bool:
	return Inimigo.inimigoExiste(alvo_id)

func escanearArea() -> Array:
	return Inimigo.escanear_area()

func nomeInimigo(alvo_id: String) -> String:
	return Inimigo.inimigo_nome(alvo_id)

func obterPosicaoXInimigo(alvo_id: String) -> int:
	return Inimigo.inimigo_posicaoX(alvo_id)

func obterPosicaoYInimigo(alvo_id: String) -> int:
	return Inimigo.inimigo_posicaoY(alvo_id)

func obterVidaInimigo(alvo_id: String) -> float:
	return Inimigo.inimigo_vida(alvo_id)


#Produtos

func usar_item_cinto(indice: int):
	Produtos.usar_item_cinto(indice)

func usar_item_mochila():
	Produtos.usar_item_mochila()

func comprar(item: String):
	Produtos.comprar(item)

func venderTudo():
	Produtos.vender_tudo()


#Outros

func escreva(texto: String) -> void:
	Outros.debug_escreva(texto)




# ==============================================================================
# LÓGICA INTERNA DAS CLASSES
# ==============================================================================

class Inimigo:
	static func escanear_area() -> Array:
		var tree = Engine.get_main_loop()
		var inimigos = tree.get_nodes_in_group("Enemy")
		var player = tree.get_first_node_in_group("Player")
		if inimigos.size() == 0 or not player:
			return []
		var raio = 300.0
		var posicao_jogador = player.global_position
		var inimigos_proximos_ids = []
		for inimigo in inimigos:
			if is_instance_valid(inimigo):
				var distancia = posicao_jogador.distance_to(inimigo.global_position)
				if distancia <= raio:
					inimigos_proximos_ids.append(inimigo.name) 
		return inimigos_proximos_ids
		
	static func inimigoExiste(alvo_id: String) -> bool:
		var tree = Engine.get_main_loop()
		if not tree: return false
		
		var inimigos = tree.get_nodes_in_group("Enemy")
		for inimigo in inimigos:
			if is_instance_valid(inimigo) and inimigo.name == alvo_id:
				return true
		return false

	static func inimigo_nome(alvo_id: String) -> String:
		var tree = Engine.get_main_loop()
		var inimigos = tree.get_nodes_in_group("Enemy")
		for inimigo in inimigos:
			if is_instance_valid(inimigo) and inimigo.name == alvo_id:
				if "type" in inimigo and inimigo.type != null:
					return inimigo.type.nome
				return "Inimigo Desconhecido"
		return "Nulo"
		
	static func inimigo_vida(alvo_id: String) -> float:
		var tree = Engine.get_main_loop()
		var inimigos = tree.get_nodes_in_group("Enemy")
		
		for inimigo in inimigos:
			if is_instance_valid(inimigo) and inimigo.name == alvo_id:
				if "health" in inimigo:
					return float(inimigo.health)
		return 0.0
		
	static func inimigo_posicaoX(alvo_id: String) -> int:
		var tree = Engine.get_main_loop()
		var tilemap = tree.get_first_node_in_group("Mapa")
		if not tilemap: return 0
		
		var inimigos = tree.get_nodes_in_group("Enemy")
		for inimigo in inimigos:
			if is_instance_valid(inimigo) and inimigo.name == alvo_id:
				return tilemap.local_to_map(inimigo.global_position).x
		return 0
		
	static func inimigo_posicaoY(alvo_id: String) -> int:
		var tree = Engine.get_main_loop()
		var tilemap = tree.get_first_node_in_group("Mapa")
		if not tilemap: return 0
		
		var inimigos = tree.get_nodes_in_group("Enemy")
		for inimigo in inimigos:
			if is_instance_valid(inimigo) and inimigo.name == alvo_id:
				return tilemap.local_to_map(inimigo.global_position).y
		return 0

class Partida:
	static var em_arena: bool = false

	static func escapar():
		if not em_arena:
			return
		em_arena = false
		
		var tree = Engine.get_main_loop()
		tree.call_group("Terminal", "iniciar_cooldown_seguranca")
		
		var player = tree.get_first_node_in_group("Player")
		if player:
			if "invulneravel" in player:
				player.invulneravel = true
			
			if player.has_method("limpar_buffs_de_pocao"):
				player.limpar_buffs_de_pocao()
				
		var jogo_main = tree.root.get_node_or_null("Jogo")
		if jogo_main and jogo_main.has_method("fazer_transicao_tv"):
			jogo_main.fazer_transicao_tv(jogo_main.CENA_VILAREJO, "vilarejo")

	static func getTempo() -> int:
		var tree = Engine.get_main_loop()
		if not tree:
			return 0
			
		var spawner = tree.get_first_node_in_group("Spawner")
		
		if not spawner:
			spawner = tree.root.find_child("Spawner", true, false)
			
		if is_instance_valid(spawner) and "total_time_seconds" in spawner:
			return spawner.total_time_seconds
			
		return 0

	static func tesouro():
		var tree = Engine.get_main_loop()
		var bau = tree.get_first_node_in_group("Tesouro")
		var tilemap = tree.get_first_node_in_group("Mapa")
		
		if not bau or not tilemap: 
			return null
			
		return tilemap.local_to_map(bau.global_position)

	static func tesouroX():
		var pos = tesouro()
		return pos.x if pos != null else -1

	static func tesouroY():
		var pos = tesouro()
		return pos.y if pos != null else -1

	static func arena(nome: String):
		var tree = Engine.get_main_loop()
		
		if em_arena:
			tree.call_group("Terminal", "mostrar_erro", "Você já está em uma arena!\nUse a interface para escapar primeiro.")
			return
			
		tree.call_group("Terminal", "iniciar_cooldown_seguranca")
			
		var jogo_main = tree.root.get_node_or_null("Jogo")
		if not jogo_main:
			printerr("ERRO: Cena principal 'Jogo' não encontrada.")
			return
		var novo_stage_data = ArenasDB.get_stage_data(nome)

		if novo_stage_data != null:
			em_arena = true
			
			FuncoesNativas._posicao_inicializada = false 
			
			if jogo_main.has_method("carregar_arena_via_codigo"):
				jogo_main.carregar_arena_via_codigo(novo_stage_data)
			else:
				printerr("ERRO: Função 'carregar_arena_via_codigo' não encontrada em jogo.gd")
		else:
			tree.call_group("Terminal", "mostrar_erro", "A arena '" + nome + "' não foi encontrada no banco de dados.")
			return
			
class Jogador:
	static func mover_via_codigo(direcao: String) -> bool:
		var tree = Engine.get_main_loop()
		var player = tree.get_first_node_in_group("Player")
		var dir_limpa = direcao.to_lower().strip_edges()
		
		if FuncoesNativas._cache_pode_mover.has(dir_limpa) and FuncoesNativas._cache_pode_mover[dir_limpa]:
			
			var direcoes_vetores = {
				"cima": Vector2i(0, -1),
				"baixo": Vector2i(0, 1),
				"esquerda": Vector2i(-1, 0),
				"direita": Vector2i(1, 0)
			}
			
			var tile_map = tree.get_first_node_in_group("Mapa")
			
			if tile_map and player:
				var pos_visual_grid = tile_map.local_to_map(tile_map.to_local(player.global_position))
				if pos_visual_grid != FuncoesNativas._coordenada_logica_atual:
					player.global_position = tile_map.to_global(tile_map.map_to_local(FuncoesNativas._coordenada_logica_atual))

			FuncoesNativas._coordenada_logica_atual += direcoes_vetores[dir_limpa]
			
			if tile_map:
				for dir_nome in direcoes_vetores:
					var coord_futura = FuncoesNativas._coordenada_logica_atual + direcoes_vetores[dir_nome]
					
					var tem_chao = tile_map.get_cell_source_id(0, coord_futura) != -1
					var sem_obstaculo = tile_map.get_cell_source_id(1, coord_futura) == -1
					var caminho_livre = tem_chao and sem_obstaculo
					
					FuncoesNativas._cache_pode_mover[dir_nome] = caminho_livre
			
			HistoricoAcoes.registrar_movimento(dir_limpa)
			mover(direcao)
			return true
		else:
			player.feedback_erro_comando()
			return false
		
	static func mover(direcao: String) -> void:
		var tree = Engine.get_main_loop()
		var player = tree.get_first_node_in_group("Player")
		if not player: return

		var vetor_dir := Vector2.ZERO
		match direcao.to_lower():
			"cima": vetor_dir = Vector2.UP
			"baixo": vetor_dir = Vector2.DOWN
			"esquerda": vetor_dir = Vector2.LEFT
			"direita": vetor_dir = Vector2.RIGHT
		
		if vetor_dir != Vector2.ZERO:
			player.input_dir = vetor_dir
			player.move()

	static func posicaoX():
		var coord = posicao()
		return coord.x if coord != null else -1

	static func posicaoY():
		var coord = posicao()
		return coord.y if coord != null else -1

	static func posicao():
		var tree = Engine.get_main_loop()
		var player = tree.get_first_node_in_group("Player")
		var tilemap = tree.get_first_node_in_group("Mapa")
		if not player or not tilemap: return Vector2.ZERO
		return tilemap.local_to_map(player.global_position)

	static func atacar(alvo_id: String, tipo_ataque: String) -> bool:
		var tree = Engine.get_main_loop()
		var player = tree.get_first_node_in_group("Player")
		var inimigos = tree.get_nodes_in_group("Enemy")
		
		if not player or player.health <= 0: return false
		
		var ataque_data = AtaquesDB.get_ataque(tipo_ataque)
		
		# ERRO 1: Ataque nem existe no jogo
		if ataque_data == null:
			tree.call_group("Terminal", "mostrar_erro", "O ataque '" + tipo_ataque + "' não foi encontrado no grimório.")
			return false
		
		# ERRO 2: Faltou requisito (sequência, dinheiro, etc)
		if not Constantes.REQUISITOS_DESATIVADOS:
			for req in ataque_data.requisitos:
				if not req.verificar(player, ataque_data):
					player.feedback_erro_comando()
					Outros.debug_escreva(TranslationServer.translate("ATAQUE_REQUISITO_NAO_ATENDIDO_PREFIXO") + ataque_data.nome + TranslationServer.translate("ATAQUE_REQUISITO_NAO_ATENDIDO_SUFIXO"), Color(0.54509807, 0, 0, 1) )
					return false
				
		var alvo_encontrado = false
		
		for inimigo in inimigos:
			if is_instance_valid(inimigo) and inimigo.name == alvo_id:
				alvo_encontrado = true
				var distancia = player.global_position.distance_to(inimigo.global_position)
				
				# ERRO 3: Inimigo está muito longe
				if distancia > FuncoesNativas.ALCANCE_MAXIMO:
					player.feedback_erro_comando()
					return false
					
				# SUCESSO: Tudo certo, o ataque acontece!
				if ataque_data.has_method("activate"):
					ataque_data.activate(player, inimigo, tree)
					HistoricoAcoes.registrar_ataque(tipo_ataque)
					return true
				else:
					# ERRO 4: Script da arma está quebrado
					player.feedback_erro_comando()
					return false
					
		# ERRO 5: Inimigo com esse ID não foi encontrado na arena
		if not alvo_encontrado:
			player.feedback_erro_comando()
			return false
			
		return false
				
	static func getVidaAtual() -> int:
		var tree = Engine.get_main_loop()
		var player = tree.get_first_node_in_group("Player")
		if player and "health" in player:
			return player.health
		return 0

class Produtos:
	static func comprar(item: String):
		var tree = Engine.get_main_loop()
		var produto_data = ProdutosDB.get_produto(item)
		
		if produto_data == null:
			tree.call_group("Terminal", "mostrar_erro", "O item '" + item + "' não foi catalogado.")
			return
		
		var lista_atual = Inventario.get_lista_ativa()
		var tem_espaco = false
		for slot in lista_atual:
			if slot == null:
				tem_espaco = true
				break
		
		if not tem_espaco:
			if Constantes.DEBUG: 
				print("Este compartimento está cheio!")
			_disparar_erro_botao_loja(produto_data)
			return false
		
		var compra_aprovada = Inventario.tentar_comprar_via_botao(produto_data)
		
		if compra_aprovada:
			if Constantes.DEBUG: 
				print("Compra de " + item + " efetuada com sucesso!")
			return true
		else:
			if Constantes.DEBUG and produto_data.custo_item_simples != null: 
				print("Compra não efetuada, te falta o seguinte recurso: " + str(produto_data.custo_quantidade_simples) + " " + produto_data.custo_item_simples.nome)
			_disparar_erro_botao_loja(produto_data)
			return false
	
	static func usar_item_mochila():
		if Inventario.inventario_ativo != Inventario.TipoInventario.MOCHILA:
			if Constantes.DEBUG: print("Falha: A mochila não é o inventário ativo no momento!")
			return false
			
		for i in range(Inventario.itens_mochila.size() - 1, -1, -1):
			var produto_usado = Inventario.itens_mochila[i]
			
			if produto_usado != null:
				Inventario.itens_mochila[i] = null
				Inventario.inventario_atualizado.emit()
				Inventario.inventario_comprados_atualizado.emit()
				
				var tree = Engine.get_main_loop()
				var player = tree.get_first_node_in_group("Player")
				if player and player.has_method("consumir_pocao"):
					player.consumir_pocao(produto_usado)
				
				if Constantes.DEBUG: print("Você usou o item do topo da mochila: ", produto_usado.nome)
				return true

		if Constantes.DEBUG: print("Falha: A mochila está completamente vazia!")
		return false

	static func usar_item_cinto(index):
		if Inventario.inventario_ativo != Inventario.TipoInventario.CINTO:
				if Constantes.DEBUG: print("Falha: O cinto não é o inventário ativo no momento!")
				return false
				
		if index >= 0 and index < Inventario.itens_cinto.size():
			var produto_usado = Inventario.itens_cinto[index]
			
			if produto_usado != null:
				Inventario.itens_cinto[index] = null
				Inventario.inventario_atualizado.emit()
				Inventario.inventario_comprados_atualizado.emit()

				var tree = Engine.get_main_loop()
				var player = tree.get_first_node_in_group("Player")
				if player and player.has_method("consumir_pocao"):
					player.consumir_pocao(produto_usado)

				if Constantes.DEBUG: print("Você usou o item do cinto: ", produto_usado.nome)
				return true

			else:
				if Constantes.DEBUG: print("Não há nenhum item no índice ", index, " do cinto.")
				return false
	
	static func vender_tudo():
		Inventario.vender_tudo()
		
	static func _disparar_erro_botao_loja(produto_data: ProdutoLoja) -> void:
			var tree = Engine.get_main_loop()
			for botao in tree.get_nodes_in_group("BotoesProduto"):
				if is_instance_valid(botao) and botao.is_visible_in_tree() and botao.produto == produto_data:
					if botao.has_method("disparar_erro"):
						botao.disparar_erro()

class Outros:
	static func debug_escreva(texto: String, cor_personalizada: Color = Color.TRANSPARENT):
		Engine.get_main_loop().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "Jogo", "escrever_debug", texto, cor_personalizada)
