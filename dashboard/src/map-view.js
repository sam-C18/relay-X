/**
 * Integration seam for a map SDK. Inject an adapter with render(messages) and
 * dispose(); this foundation deliberately selects no map vendor or dependency.
 */
export class SosMapView {
  constructor(container, adapter = null) {
    this.container = container;
    this.adapter = adapter;
  }

  render(messages) {
    if (this.adapter) {
      this.adapter.render(messages);
      return;
    }
    this.container.dataset.messageCount = String(messages.length);
  }

  dispose() {
    this.adapter?.dispose?.();
  }
}
