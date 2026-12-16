const feed = document.querySelector('#feed')
const statusLine = document.querySelector('#status')
function element(tag, value) {
  const node = document.createElement(tag)
  node.textContent = value
  return node
}
async function send(event) {
  try {
    const response = await fetch('/' + event)
    if (!response.ok) throw Error(response.status)
    const {payload, logs} = await response.json()
    if (!payload) {
      statusLine.textContent = 'PR filtrada. Apenas PRs de alto risco geram aviso.'
      return
    }
    if (logs.some(line => line.includes('failed'))) {
      statusLine.textContent = 'Falha simulada. A mensagem não chegou ao canal.'
      return
    }
    const card = new AdaptiveCards.AdaptiveCard()
    card.parse(payload.attachments[0].content)
    const article = document.createElement('article')
    const meta = document.createElement('div')
    meta.className = 'meta'
    meta.append(element('strong', 'Morphix'), element('span', event === 'rc' ? '# morphix-releases' : '# morphix-revisao'),
      element('time', new Date().toLocaleTimeString('pt-BR')))
    const details = document.createElement('details')
    details.append(element('summary', 'Ver JSON e registro do envio'), element('pre', JSON.stringify(payload, null, 2) + '\n' + logs.join('\n')))
    card.onExecuteAction = action => {
      details.open = true
      statusLine.textContent = 'Link simulado · ' + action.url
      details.scrollIntoView({block:'nearest'})
    }
    article.append(meta, card.render(), details)
    feed.prepend(article)
    statusLine.textContent = 'Recebido no simulador · ' + feed.childElementCount + ' na caixa de entrada'
  } catch (error) {
    console.error(error)
    statusLine.textContent = 'Não foi possível carregar o cartão. Confira o servidor local.'
  }
}
for (const button of document.querySelectorAll('[data-event]')) {
  button.onclick = () => send(button.dataset.event)
}
document.querySelector('#clear').onclick = () => {
  feed.replaceChildren()
  statusLine.textContent = 'Caixa de entrada vazia.'
}
async function start() {
  await send('rc')
  await send('pr')
}
start()
