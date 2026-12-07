extends Node

@export var lista_de_produtos: Array[ProdutoLoja] = []

func get_produto(identificador: String) -> ProdutoLoja:
	var id_limpo = identificador.to_lower().strip_edges()
	
	for produto in lista_de_produtos:
		if produto == null:
			continue
		if produto.nome.to_lower().strip_edges() == id_limpo:
			return produto
		if TranslationServer.translate(produto.nome).to_lower().strip_edges() == id_limpo:
			return produto
			
	return null

func listar_produtos():
	for i in lista_de_produtos:
		if Constantes.DEBUG: print(i.nome)
