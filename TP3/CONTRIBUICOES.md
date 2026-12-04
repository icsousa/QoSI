# Contribuições — Grupo 6

| Membro | Número | Conta GitHub |
| --- | --- | --- |
| Ivo Costa Sousa | pg63976 | `icsousa` |
| João Afonso Almeida Sousa | pg62405 | **[a preencher]** |
| João Carlos Teixeira Neiva | pg63978 | `JTN210` |

Os commits mostram quem submeteu cada alteração, não necessariamente quem a escreveu: parte do trabalho foi feita em conjunto e submetida por um só membro. A tabela "Por membro" é a divisão acordada pelo grupo.

## Registo por fase (a partir do histórico do Git)

| Data | Commit | Autor | Fase | O que entrou |
| --- | --- | --- | --- | --- |
| 03/11/2026 | `d4aaec0` | Ivo Sousa | 1 | Primeira versão do projeto: proposta (`doc/proposta.tex`), topologia (`topologia.py`), imagem Docker (`docker/Dockerfile`), cenários de tráfego (`trafego/run_cenario.sh`, `campanha.sh`, `resumo.py`) e `README.md` |
| 13/11/2026 | `c96b372` | João Neiva | 1 | `sysctls` dos contentores na topologia, instalação da VM (`instalar_vm.sh`), `README.md`, `.gitignore` e limpeza dos ficheiros auxiliares do LaTeX |
| 13/11/2026 | `510aa0d` | João Neiva | 1 | Revisão final da proposta entregue |
| 20/11/2026 | `14abc20` | João Neiva | 2 | As quatro VNFs (`vnfs/fw`, `cls`, `tc`, `mon`), o marcador Scapy, o exporter Prometheus, o dashboard Grafana, a orquestração (`vnfs/cadeia.sh`), os testes isolados (`vnfs/testar.sh`) e a agregação estatística (`trafego/agregar.py`) |
| 04/12/2026 | por submeter | **[a preencher]** | 3 e 4 | Cadeia `input` da firewall e monitorização de r1/r2; misturas de carga, abuso EF, pps e falhas; `trafego/experiencias.sh` e `graficos.py`; execução das experiências na VM; relatório final (`doc/relatorio.tex`) |

## Por membro

**[a preencher pelo grupo: o que cada um fez, incluindo o que não aparece nos commits — por exemplo testes na VM, revisão, escrita do relatório, gravação do vídeo]**

| Membro | Contribuições |
| --- | --- |
| Ivo Costa Sousa | Proposta (primeira versão), topologia em Containernet, imagem Docker, primeiros cenários de tráfego. **[completar]** |
| João Afonso Almeida Sousa | **[a preencher]** |
| João Carlos Teixeira Neiva | Instalação da VM, revisão da proposta, implementação das VNFs e dos testes isolados (fase 2), experiências e relatório (fases 3 e 4). **[completar]** |

## Ferramentas de apoio

Parte do código das fases 3 e 4 e o rascunho do relatório final foram feitos com a ajuda de um assistente de IA (Claude Code), sob orientação do grupo, que reviu, testou na VM e validou os resultados. **[confirmar com o grupo e com as regras da UC]**
