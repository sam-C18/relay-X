// This file makes the MAP with red pins

export class SosMapView {
  constructor(container, adapter = null) {
    this.container = container;
    this.adapter = adapter;
    this.map = null;
    this.markers = [];
    this.setupMap();
  }

  setupMap() {
    // If Leaflet is not loaded yet, load it
    if (typeof L === 'undefined') {
      const link = document.createElement('link');
      link.rel = 'stylesheet';
      link.href = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css';
      document.head.appendChild(link);

      const script = document.createElement('script');
      script.src = 'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js';
      script.onload = () => this.createMap();
      document.head.appendChild(script);
    } else {
      this.createMap();
    }
  }

  createMap() {
    // Create map centered on Bengaluru
    this.map = L.map(this.container).setView([12.9716, 77.5946], 13);
    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png').addTo(this.map);
    // Fix map size
    setTimeout(() => this.map.invalidateSize(), 200);
  }

  render(messages) {
    if (this.adapter) {
      this.adapter.render(messages);
      return;
    }
    if (!this.map) return;

    // Remove old pins
    this.markers.forEach(m => this.map.removeLayer(m));
    this.markers = [];

    // Add new pins
    messages.forEach(msg => {
      const lat = msg.location?.lat || msg.lat;
      const lng = msg.location?.lng || msg.lng;
      if (lat == null || lng == null) return;

      const isRescued = (msg.status || '').toLowerCase().includes('rescue');
      const color = isRescued ? 'green' : 'red';

      const marker = L.circleMarker([lat, lng], {
        color: color,
        fillColor: color,
        fillOpacity: 0.8,
        radius: 10
      }).addTo(this.map);

      marker.bindPopup(`<b>${msg.senderName || 'Unknown'}</b><br>${msg.text || msg.message || ''}<br>Status: ${msg.status || 'NEW'}`);
      this.markers.push(marker);
    });

    this.container.dataset.messageCount = String(messages.length);
  }

  dispose() {
    this.adapter?.dispose?.();
    if (this.map) this.map.remove();
  }
}