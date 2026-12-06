function element(tag, className, text) {
  const node = document.createElement(tag);
  node.className = className;
  node.textContent = text;
  return node;
}

export function renderSosList(list, messages) {
  list.replaceChildren();
  for (const message of messages) {
    const item = document.createElement('li');
    item.className = 'sos-card';
    item.append(
      element('strong', 'message-id', message.messageId),
      element('span', 'message-status', message.status),
      element('span', 'message-location', `${message.location.latitude.toFixed(5)}, ${message.location.longitude.toFixed(5)} · ±${message.location.accuracyMeters} m`),
      element('time', 'message-time', new Date(message.createdAt).toLocaleString()),
      element('span', 'message-hops', `${message.hopCount} hops · expires ${new Date(message.expiresAt).toLocaleTimeString()}`),
    );
    list.append(item);
  }
}
