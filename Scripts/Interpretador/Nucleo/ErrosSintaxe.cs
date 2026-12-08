#nullable enable
using System;
using System.Collections.Generic;
using System.IO;
using System.Text.RegularExpressions;
using Antlr4.Runtime;

namespace Grimorio.Interpretador
{
	/// <summary>Dados brutos de um erro reportado pelo ANTLR.</summary>
	public readonly record struct DetalheErroSintaxe(
		int Linha,          // linha (base 1) do token problemático
		int LinhaAnterior,  // linha do último token válido antes dele (útil para "faltou X")
		string Simbolo,     // texto do token problemático ("" quando é o fim do arquivo)
		string SimboloAnterior, // texto do último token válido antes dele ("" se não houver)
		bool FimDoArquivo,
		string MensagemAntlr,
		bool Lexico);

	/// <summary>Tipos de erro de sintaxe reconhecidos (independentes de idioma).</summary>
	public enum TipoErroSintaxe
	{
		CaractereInvalido,
		FaltaFecharBloco,      // faltou '}'
		FaltaAbrirBloco,       // faltou '{'
		DoisPontosEmVezDeChave,// sintaxe antiga: se(x):
		FaltaFecharParenteses,
		FaltaAbrirParenteses,
		FaltaFecharColchete,
		ChaveSobrando,         // '}' sem bloco aberto
		UsouChaves,            // estilo ":"/fim: o jogador escreveu { ou }
		FaltaDoisPontos,       // faltou ':' no fim do cabeçalho
		FaltaFim,              // faltou 'fim se' / 'fim enquanto' / 'fim funcao'
		FimSobrando,           // 'fim' sem bloco aberto
		FimErrado,             // 'fim' com a palavra errada (extra = a esperada)
		BlocoVazio,            // '{ }' sem nenhum comando (comentário não conta)
		CodigoVazio,           // só comentários / nada para executar
		CodigoTerminouCedo,
		TermoInesperado,       // mismatched input
		TermoSobrando,         // extraneous input
		ComandoDesconhecido,   // no viable alternative
		Generico,
	}

	/// <summary>
	/// Classifica erros do ANTLR e gera mensagens amigáveis.
	/// Cada idioma fornece os textos em <see cref="Texto"/> e pode
	/// interceptar casos próprios em <see cref="DicaEspecifica"/>.
	/// O estilo de bloco do idioma (":" + "fim se" ou "{ }") define como os erros são classificados.
	/// </summary>
	public abstract class TradutorErrosSintaxe
	{
		/// <summary>true se a gramática do idioma usa { } para blocos; false para ":" + "fim se/enquanto/funcao".</summary>
		protected virtual bool EstiloChaves => false;

		/// <summary>Palavra que fecha os blocos no estilo ":" ("fim" em português, "end" em inglês).</summary>
		protected virtual string PalavraFim => "fim";

		/// <summary>Palavras que vêm depois da PalavraFim, na ordem se/enquanto/função ("fim se"; "end if").</summary>
		protected virtual string[] EstruturasFim => new[] { "se", "enquanto", "funcao" };

		/// <summary>Texto da mensagem. `extra` é o símbolo problemático (pode ser vazio) ou, em FimErrado, a palavra esperada.</summary>
		protected abstract string Texto(TipoErroSintaxe tipo, string extra);

		/// <summary>Chance de o idioma tratar um caso específico. Retorne null para seguir o fluxo padrão.</summary>
		protected virtual ErroCodigo? DicaEspecifica(DetalheErroSintaxe d) => null;

		public ErroCodigo Traduzir(DetalheErroSintaxe d)
		{
			var especifico = DicaEspecifica(d);
			if (especifico.HasValue) return especifico.Value;

			var (tipo, linha, extra) = EstiloChaves ? ClassificarChaves(d) : ClassificarFim(d);
			return new ErroCodigo(linha, Texto(tipo, extra));
		}

		// ---------------------------------------------------------------
		// Estilo ":" + "fim se" / "fim enquanto" / "fim funcao"
		// ---------------------------------------------------------------
		private (TipoErroSintaxe tipo, int linha, string extra) ClassificarFim(DetalheErroSintaxe d)
		{
			string msg = d.MensagemAntlr ?? "";

			// '{' e '}' não existem na linguagem: aparecem como caractere inválido, mas o jogador está usando chaves.
			if (d.Lexico)
			{
				if (d.Simbolo == "{" || d.Simbolo == "}") return (TipoErroSintaxe.UsouChaves, d.Linha, d.Simbolo);
				return (TipoErroSintaxe.CaractereInvalido, d.Linha, d.Simbolo);
			}

			bool esperando = msg.Contains("expecting");
			// Só a parte "esperada" interessa: a mensagem também cita o símbolo problemático ("extraneous input 'fim' ...").
			string esperado = esperando ? msg.Substring(msg.IndexOf("expecting", StringComparison.Ordinal)) : "";
			bool faltaToken = msg.StartsWith("missing ");
			bool esperaFim = msg.StartsWith($"missing '{PalavraFim}'") || esperado.Contains($"'{PalavraFim}'");
			bool quebrouLinha = d.Linha > d.LinhaAnterior;

			if (d.FimDoArquivo && d.SimboloAnterior == "") return (TipoErroSintaxe.CodigoVazio, Math.Max(1, d.Linha), "");
			if (esperaFim && (d.FimDoArquivo || faltaToken)) return (TipoErroSintaxe.FaltaFim, d.LinhaAnterior, "");
			if (d.Simbolo == PalavraFim && !esperaFim) return (TipoErroSintaxe.FimSobrando, d.Linha, "");

			// "fim" seguido da palavra errada ou sem palavra: o parser sabe qual era a esperada.
			if (d.SimboloAnterior == PalavraFim || faltaToken)
			{
				var esperadas = new List<string>();
				// "missing 'se' at 'enquanto'": a palavra esperada é a primeira entre aspas.
				var faltando = Regex.Match(msg, "^missing '([^']+)'");
				string alvo = faltaToken ? (faltando.Success ? "'" + faltando.Groups[1].Value + "'" : "") : esperado;
				foreach (var palavra in EstruturasFim)
					if (alvo.Contains("'" + palavra + "'")) esperadas.Add(palavra);
				if (esperadas.Count == 1 && (d.SimboloAnterior == PalavraFim || faltaToken))
					return (TipoErroSintaxe.FimErrado, d.Simbolo == "" ? d.LinhaAnterior : d.Linha, esperadas[0]);
			}

			if (msg.Contains("missing ':'")) return (TipoErroSintaxe.FaltaDoisPontos, d.LinhaAnterior, "");
			if (quebrouLinha && esperando && msg.Contains("':'")) return (TipoErroSintaxe.FaltaDoisPontos, d.LinhaAnterior, "");

			return ClassificarComum(d, msg, esperando, quebrouLinha);
		}

		// ---------------------------------------------------------------
		// Estilo "{ }" (interpretador em inglês, por enquanto)
		// ---------------------------------------------------------------
		private static (TipoErroSintaxe tipo, int linha, string extra) ClassificarChaves(DetalheErroSintaxe d)
		{
			string msg = d.MensagemAntlr ?? "";

			// ':' não existe nessa gramática: é erro léxico, mas quase sempre é a sintaxe com dois pontos.
			if (d.Simbolo == ":") return (TipoErroSintaxe.DoisPontosEmVezDeChave, d.Linha, d.Simbolo);
			if (d.Lexico) return (TipoErroSintaxe.CaractereInvalido, d.Linha, d.Simbolo);

			bool esperando = msg.Contains("expecting");
			bool esperaFechaChave = msg.Contains("missing '}'") || (esperando && msg.Contains("'}'"));
			bool esperaAbreChave = msg.Contains("missing '{'") || (esperando && msg.Contains("'{'"));
			bool quebrouLinha = d.Linha > d.LinhaAnterior;

			// Nessa gramática cada bloco exige ao menos um comando.
			if (d.Simbolo == "}" && d.SimboloAnterior == "{") return (TipoErroSintaxe.BlocoVazio, d.LinhaAnterior, "");
			if (d.FimDoArquivo && d.SimboloAnterior == "") return (TipoErroSintaxe.CodigoVazio, Math.Max(1, d.Linha), "");
			if (d.FimDoArquivo && esperaFechaChave) return (TipoErroSintaxe.FaltaFecharBloco, d.LinhaAnterior, "");
			if (msg.StartsWith("extraneous input '}'")) return (TipoErroSintaxe.ChaveSobrando, d.Linha, "");
			if (msg.Contains("missing '}'")) return (TipoErroSintaxe.FaltaFecharBloco, d.LinhaAnterior, "");
			if (esperaAbreChave && !esperaFechaChave) return (TipoErroSintaxe.FaltaAbrirBloco, d.LinhaAnterior, "");

			return ClassificarComum(d, msg, esperando, quebrouLinha);
		}

		// Erros que independem do estilo de bloco.
		private static (TipoErroSintaxe tipo, int linha, string extra) ClassificarComum(DetalheErroSintaxe d, string msg, bool esperando, bool quebrouLinha)
		{
			if (d.FimDoArquivo) return (TipoErroSintaxe.CodigoTerminouCedo, d.LinhaAnterior, "");
			if (msg.Contains("missing ')'")) return (TipoErroSintaxe.FaltaFecharParenteses, d.LinhaAnterior, "");
			if (msg.Contains("missing '('")) return (TipoErroSintaxe.FaltaAbrirParenteses, d.Linha, "");
			if (msg.Contains("missing ']'")) return (TipoErroSintaxe.FaltaFecharColchete, d.LinhaAnterior, "");
			if (quebrouLinha && esperando && msg.Contains("')'")) return (TipoErroSintaxe.FaltaFecharParenteses, d.LinhaAnterior, "");
			if (quebrouLinha && esperando && msg.Contains("']'")) return (TipoErroSintaxe.FaltaFecharColchete, d.LinhaAnterior, "");
			if (msg.StartsWith("mismatched input")) return (TipoErroSintaxe.TermoInesperado, d.Linha, d.Simbolo);
			if (msg.StartsWith("extraneous input")) return (TipoErroSintaxe.TermoSobrando, d.Linha, d.Simbolo);
			if (msg.StartsWith("no viable alternative")) return (TipoErroSintaxe.ComandoDesconhecido, d.Linha, d.Simbolo);
			return (TipoErroSintaxe.Generico, d.Linha, d.Simbolo);
		}
	}

	/// <summary>
	/// Listener que coleta TODOS os erros de lexer e parser (sem lançar exceção),
	/// para o editor marcar todas as linhas problemáticas de uma vez.
	/// Funciona com qualquer gramática ANTLR.
	/// </summary>
	public sealed class ColetorErrosSintaxe : BaseErrorListener, IAntlrErrorListener<int>
	{
		private readonly TradutorErrosSintaxe _tradutor;
		private readonly List<ErroCodigo> _erros = new();
		private readonly HashSet<int> _linhasComErro = new();

		public IReadOnlyList<ErroCodigo> Erros => _erros;

		public ColetorErrosSintaxe(TradutorErrosSintaxe tradutor) { _tradutor = tradutor; }

		/// <summary>Anexa o coletor a um lexer e parser recém-criados (remove os listeners padrão do console).</summary>
		public void Anexar(Lexer lexer, Parser parser)
		{
			lexer.RemoveErrorListeners();
			lexer.AddErrorListener(this);
			parser.RemoveErrorListeners();
			parser.AddErrorListener(this);
		}

		// Erros do parser
		public override void SyntaxError(TextWriter output, IRecognizer recognizer, IToken offendingSymbol,
			int line, int charPositionInLine, string msg, RecognitionException e)
		{
			bool fim = offendingSymbol == null || offendingSymbol.Type == TokenConstants.EOF;
			string simbolo = fim ? "" : offendingSymbol!.Text ?? "";

			int linhaAnterior = line;
			string simboloAnterior = "";
			if (recognizer is Parser parser)
			{
				var anterior = parser.TokenStream.LT(-1);
				if (anterior != null && anterior.Type != TokenConstants.EOF)
				{
					linhaAnterior = anterior.Line;
					simboloAnterior = anterior.Text ?? "";
				}
			}
			// Em "no viable alternative" os tokens anteriores ainda estão no lookahead (não consumidos):
			// o início da tentativa é o token que de fato precede o problemático (ex.: "fim" em "fim se").
			if (e is NoViableAltException semAlternativa && semAlternativa.StartToken != null
				&& semAlternativa.StartToken != offendingSymbol && semAlternativa.StartToken.Type != TokenConstants.EOF)
			{
				linhaAnterior = semAlternativa.StartToken.Line;
				simboloAnterior = semAlternativa.StartToken.Text ?? "";
			}

			Adicionar(new DetalheErroSintaxe(line, linhaAnterior, simbolo, simboloAnterior, fim, msg, Lexico: false));
		}

		// Erros do lexer (caractere que não pertence à linguagem)
		public void SyntaxError(TextWriter output, IRecognizer recognizer, int offendingSymbol,
			int line, int charPositionInLine, string msg, RecognitionException e)
		{
			string simbolo = "";
			int ini = msg.IndexOf("at: '", StringComparison.Ordinal);
			if (ini >= 0)
			{
				ini += 5;
				int fimAspas = msg.LastIndexOf('\'');
				if (fimAspas > ini) simbolo = msg.Substring(ini, fimAspas - ini);
			}
			Adicionar(new DetalheErroSintaxe(line, line, simbolo, "", false, msg, Lexico: true));
		}

		private void Adicionar(DetalheErroSintaxe detalhe)
		{
			var erro = _tradutor.Traduzir(detalhe);
			// Uma mensagem por linha: o primeiro erro costuma ser o mais útil; os seguintes são efeito cascata.
			if (_linhasComErro.Add(erro.Linha)) _erros.Add(erro);
		}
	}
}
