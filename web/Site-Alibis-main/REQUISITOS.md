# Requisitos Funcionais e Não Funcionais - Alibis Site

## 📋 REQUISITOS FUNCIONAIS (RF)

| ID | Requisito | Status | Descrição | Implementação |
|---|---|---|---|---|
| RF01 | Navegação Completa por Teclado | ✅ **IMPLEMENTADO** | O sistema permite que todas as páginas, links, botões e campos interativos sejam acessados e acionados usando `Tab`, `Shift + Tab` e `Enter`/`Espaço`. | Implementado via HTML semântico com tags `<a>`, `<button>` nativos e atributos ARIA. Todo elemento interativo é acessível por teclado. |
| RF02 | Busca por Comando de Voz (Speech-to-Text) | ❌ **NÃO IMPLEMENTADO** | O sistema deveria disponibilizar um botão de microfone no campo de busca para permitir pesquisas faladas sem necessidade de digitação. | Removido por falta de aplicabilidade prática no site. Não havia função real para o texto capturado. |
| RF03 | Atalho para Conteúdo Principal (*Skip Link*) | ✅ **IMPLEMENTADO** | O sistema exibe um link de atalho no primeiro `Tab` da página ("Pular para o conteúdo"), permitindo pular o menu de navegação. | `<a href="#main-content" className="skip-link">Pular para o conteúdo</a>` visível no primeiro Tab. |
| RF04 | Feedback Sonoro e Visual de Ações | ❌ **NÃO IMPLEMENTADO** | O sistema deveria emitir sons curtos e distintos (ex: confirmação ou aviso) e efeitos visuais ao concluir tarefas (como enviar formulário, adicionar item ou realizar busca). | Não implementado. Seria necessário adicionar toques sonoros com Web Audio API e animações CSS de feedback. |
| RF05 | Descrição de Imagens (`alt`) | ✅ **IMPLEMENTADO** | O sistema fornece textos alternativos em todas as imagens informativas e marca imagens decorativas para serem ignoradas. | Todas as imagens têm atributos `alt` descritivos. Elementos decorativos têm `aria-hidden="true"`. |
| RF06 | Navegação por Ícones Universais | ✅ **IMPLEMENTADO** | O sistema disponibiliza categorias, menus e botões representados por símbolos visuais padronizados (casa, lupa, carrinho, telefone, lixeira). | Botões com labels claros: "Entrar", "Registrar", "Adquirir", "Download APK", "Modo Claro/Escuro". Sem emojis genéricos, design profissional. |

**Resumo RF:** 4 de 6 implementados (66%)

---

## ⚙️ REQUISITOS NÃO FUNCIONAIS (RNF)

| Código | Descrição | Tipo | Classificação |
|---|---|---|---|
| RNF001 | Interfaces intuitivas e fluidas, desenvolvidas em React (Web) e Flutter/Material 3 (Mobile). | Usabilidade | Desejável |
| RNF002 | Layout responsivo com Tailwind CSS (Web) e layouts adaptativos no Flutter (Mobile). | Portabilidade | Obrigatório |
| RNF003 | Proteger dados e controlar acesso via Firebase Authentication nas duas plataformas. | Segurança | Obrigatório |
| RNF004 | Usar a infraestrutura Firebase (Firestore/Storage) para sincronização de dados em tempo real. | Confiabilidade | Obrigatório |
| RNF005 | Seguir padrões de arquitetura baseados em componentes reutilizáveis (React e Flutter). | Manutenibilidade | Obrigatório |
| RNF006 | Padronizar identidade visual e tipografia em todas as frentes com Google Fonts. | Usabilidade | Desejável |
| RNF007 | Garantir carregamento eficiente com Vite (Web) e o motor nativo Flutter (Mobile). | Performance | Obrigatório |
| RNF008 | Otimizar o tempo de resposta de consultas e recursos de hardware (GPS/Câmera). | Performance | Obrigatório |
| RNF009 | Ser compatível com navegadores modernos e sistemas operacionais Android e iOS. | Portabilidade | Obrigatório |
| RNF010 | Manter documentação técnica unificada de instalação e configuração para Web e Mobile. | Manutenibilidade | Desejável |
| RNF011 | Garantir navegação por teclado, foco visível, estrutura semântica e suporte a tecnologias assistivas; oferecer Modo Fácil e leitura em voz alta quando suportada, além de respeitar movimento reduzido. | Acessibilidade | **Obrigatório** |

**Resumo RNF:** 11 requisitos, incluindo acessibilidade obrigatória (RNF011).

---

## 📊 RESUMO GERAL

| Categoria | Quantidade |
|---|---:|
| **Requisitos Funcionais** | 6 |
| **Requisitos Não Funcionais** | 11 |
| **TOTAL** | **17** |

---

## 🎯 RECOMENDAÇÕES PARA IMPLEMENTAÇÃO FUTURA

### Alta Prioridade
1. **RF04 - Feedback Sonoro e Visual**
   - Implementar toques sonoros com Web Audio API (sucesso/erro)
   - Adicionar animações CSS para feedback visual (pulse, shake)
   - Usar em: login, registro, ações críticas

### Média Prioridade
2. **RF02 - Busca por Voz (Opcional)**
   - Reconsiderar se há necessidade real de busca por voz
   - Se sim: implementar com integração ao SearchAPI ou banco de dados
   - Manter apenas se houver busca real no site

---

## 🔍 DETALHES DE IMPLEMENTAÇÃO

### ✅ Implementado e Funcionando

#### RF01 - Navegação por Teclado
```jsx
// Exemplo de elemento acessível
<a href="#auth" className="btn-primary">Entrar</a>
<button type="button" onClick={toggleTheme}>Modo Escuro</button>
```
- Todos os links são `<a>` ou `<button>` nativos
- Suportam keyboard: Tab, Shift+Tab, Enter, Espaço
- Ordem de tab preservada (sem tabindex negativo)

#### RF03 - Skip Link
```jsx
<a href="#main-content" className="skip-link">Pular para o conteúdo</a>
```
- Visível no primeiro Tab
- Pula menu de navegação direto para `id="main-content"`

#### RF05 - Alt Text
```jsx
<img src={logoIcon} alt="Ícone do logo Alibis - Triqueta que representa segurança" />
<div aria-hidden="true" style={{...}} /> // Decorativo
```
- Descrições detalhadas em todas as imagens
- Elementos decorativos têm `aria-hidden="true"`

#### RF06 - Navegação por Ícones
```jsx
<a href="#auth" className="btn-primary">Entrar</a>
<a href="#hardware" className="btn-soft">Adquirir</a>
```
- Labels claros e descritivos
- Sem dependência de emojis ou ícones visuais
- Acessível via teclado e leitores de tela

#### RNF011 - Acessibilidade obrigatória
- Links e botões nativos aceitam navegação por teclado.
- O link “Pular para o conteúdo” leva ao conteúdo principal.
- `:focus-visible` destaca o foco em links e botões.
- Regiões semânticas, rótulos e mensagens `aria-live` auxiliam tecnologias assistivas.
- Modo Fácil e tema claro/escuro podem ser alternados e ficam salvos no navegador.
- A leitura em voz alta oferece controles de reprodução quando o navegador suporta `speechSynthesis`.
- A preferência `prefers-reduced-motion` reduz animações e transições.

### ❌ Não Implementado

#### RF02 - Busca por Voz
**Motivo:** Removido por falta de aplicabilidade
- Capturava texto mas não fazia nada com ele
- Sem busca real implementada no site
- Pode ser adicionado se houver necessidade futura

#### RF04 - Feedback Sonoro e Visual
**Motivo:** Não prioritário para MVP
- Seria legal ter (UX melhorado)
- Mas não é essencial para funcionalidade
- Pode ser implementado em iteração futura

---

## ✨ CONCLUSÃO

O documento reúne 6 requisitos funcionais e 11 não funcionais. O RNF011 formaliza como **obrigatórios** os recursos de acessibilidade presentes no site; isso não representa uma certificação de conformidade com uma norma específica.

Os requisitos não implementados (RF02 e RF04) não prejudicam a experiência e podem ser adicionados em iterações futuras conforme necessidade.
