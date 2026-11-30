# Alterações para o notebook correr (`projeto_daa.ipynb`)

Ao correr o notebook do início ao fim apareceram dois problemas. Abaixo está o que corrigi e porquê.

---

## 1. Faltava o `dataset_train.csv` no repositório

**Erro:**
```
FileNotFoundError: [Errno 2] No such file or directory: 'datasets/dataset_train.csv'
```

**Causa:** o commit `Add datasets/` só incluiu estes dois ficheiros:
- `datasets/dataset_test_X.csv`
- `datasets/example_submission_10.csv`

O ficheiro de treino ficou de fora, por isso o notebook falha logo na secção 1 a quem clonar o repo.

**Correção:** juntei `datasets/dataset_train.csv` ao repositório (é o original do enunciado e tem cerca de 35 MB, abaixo do limite de 100 MB do GitHub).

---

## 2. Deadlock no PyTorch em macOS (secção 4.7 — MLP)

**Sintoma:** não aparece nenhum erro, mas o notebook fica encravado para sempre na célula do `TorchMLP` (secção 4.7), sempre com cerca de 0% de CPU. Esperei mais de 20 minutos e não saiu dali.

**Causa:** no macOS o kernel acaba com **duas cópias diferentes do OpenMP (`libomp.dylib`)** carregadas ao mesmo tempo:
- `torch/lib/libomp.dylib`, que vem com o PyTorch
- `<env>/lib/libomp.dylib`, que é a usada pelo scikit-learn e pelo xgboost

Quando o PyTorch tenta abrir as suas threads OpenMP, as duas runtimes entram em conflito e a thread principal fica à espera numa barreira que nunca se liberta. O stack do processo mostra isso:
```
libtorch_cpu.dylib → __kmpc_fork_call → __kmp_join_call → __psynch_cvwait
```
É um problema conhecido de PyTorch com sklearn/xgboost em macOS.

**Correção:** acrescentei uma linha na **célula 1**, logo a seguir ao `import torch`:

```python
try:
    import torch
    torch.set_num_threads(1)   # evita deadlock no macOS (PyTorch e sklearn/xgboost carregam libomp diferentes)
    from torch.nn import Module, Linear, ReLU, Dropout, CrossEntropyLoss
    ...
```

Com uma só thread o PyTorch não usa o OpenMP e o bloqueio desaparece. Como a rede é pequena (256 → 64 → 16), o treino quase não fica mais lento: o MLP demorou cerca de 9 s no CV.

Se mesmo assim der problemas, há uma alternativa: pôr `HAS_TORCH = False`, e o notebook passa a usar o `MLPClassifier` do sklearn nessa secção.

---

## Resultado depois das correções

Depois das duas correções o notebook correu inteiro: **56 células de código, 0 erros, cerca de 25 minutos** em macOS (Apple Silicon), com Python 3.14, scikit-learn 1.9.1, pandas 3.0.6 e numpy 2.5.3. O xgboost, o shap e o torch carregaram todos.

| Modelo | Macro F1 (CV) | Accuracy |
|---|---|---|
| Stacking (LR) | **0.4709** | 0.4757 |
| Voting (top-3) | 0.4649 | 0.4727 |
| HistGradientBoosting (afinado) | 0.4644 | 0.4703 |
| XGBoost | 0.4631 | 0.4709 |
| HistGradientBoosting | 0.4565 | 0.4657 |
| MLP (PyTorch) | 0.4506 | 0.4530 |
| Random Forest (afinado) | 0.4475 | 0.4627 |
| SVM | 0.4395 | 0.4471 |
| Bagging (DT) | 0.4392 | 0.4460 |
| Random Forest | 0.4305 | 0.4474 |
| Logistic Regression | 0.4279 | 0.4365 |
| Decision Tree | 0.3954 | 0.3943 |

A submissão final (Stacking (LR) com pesos por classe) teve **Macro F1 OOF = 0.4797** e gerou `submission_stacking_lr_pesos_20261130.csv`, com 3656 linhas, o mesmo formato do `example_submission_10.csv`.

---

## Resumo

| # | Problema | Ficheiro | Correção |
|---|---|---|---|
| 1 | `FileNotFoundError` no `dataset_train.csv` | `datasets/` | Adicionado o `dataset_train.csv` ao repo |
| 2 | Deadlock do PyTorch/OpenMP em macOS | `projeto_daa.ipynb`, célula 1 | `torch.set_num_threads(1)` depois do `import torch` |

O resto do notebook não foi alterado.
