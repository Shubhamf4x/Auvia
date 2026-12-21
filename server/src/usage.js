const today = () => new Date().toISOString().slice(0, 10);

export class Usage {
  constructor(state) {
    this.storage = state.storage;
  }

  async fetch(request) {
    const { change, limit } = await request.json();
    const saved = await this.storage.get('used');
    const used = saved?.day === today() ? saved.count : 0;
    if (change > 0 && used >= limit) return Response.json({ allowed: false });
    const count = Math.max(0, used + change);
    await this.storage.put('used', { day: today(), count });
    return Response.json({ allowed: true });
  }
}
