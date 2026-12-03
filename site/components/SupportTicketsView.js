/**
 * site/components/SupportTicketsView.js
 * Discord-style support ticket management interface for buyers, sellers, and admins.
 * Preserves existing WhatsApp and Discord communication links.
 */
import { MARKET_CONFIG } from '../config/contacts.js';
import { fetchUserTickets, createTicket, fetchTicketMessages, sendTicketMessage } from '../services/ticketService.js';

export function renderSupportTicketsUI(containerElement, currentUser) {
  if (!containerElement) return;

  containerElement.innerHTML = `
    <div class="support-tickets-container bg-card border border-line rounded-2xl p-6 shadow-sm">
      <div class="flex items-center justify-between border-b border-line pb-4 mb-6">
        <div>
          <h2 class="text-xl font-bold text-fg">Support & Live Tickets · تذاكر الدعم الفني</h2>
          <p class="text-xs text-muted mt-1">Talk directly with our verified support team and sellers in real-time.</p>
        </div>
        <div class="flex gap-2">
          <a href="https://wa.me/" target="_blank" rel="noopener" class="px-3 py-1.5 rounded-lg bg-emerald-600 text-white text-xs font-semibold hover:opacity-90 flex items-center gap-1.5">
            <span>WhatsApp Support</span>
          </a>
          <a href="https://discord.com/" target="_blank" rel="noopener" class="px-3 py-1.5 rounded-lg bg-indigo-600 text-white text-xs font-semibold hover:opacity-90 flex items-center gap-1.5">
            <span>Discord Community</span>
          </a>
        </div>
      </div>
      <div class="grid grid-cols-1 md:grid-cols-3 gap-6">
        <div class="md:col-span-1 border-r border-line pr-4">
          <div class="flex items-center justify-between mb-3">
            <span class="text-sm font-semibold text-fg">Your Tickets</span>
            <button id="new-ticket-btn" class="px-2.5 py-1 bg-brand text-brand-fg text-xs rounded-lg font-medium">+ New Ticket</button>
          </div>
          <div id="tickets-list" class="space-y-2 max-h-[350px] overflow-y-auto">
            <p class="text-xs text-muted">Loading tickets...</p>
          </div>
        </div>
        <div class="md:col-span-2 flex flex-col justify-between min-h-[350px]">
          <div id="ticket-chat-header" class="border-b border-line pb-3 mb-3 text-sm font-semibold text-muted">
            Select a ticket to start chatting
          </div>
          <div id="ticket-messages-box" class="flex-1 overflow-y-auto space-y-3 p-3 bg-bg/50 rounded-xl max-h-[280px] mb-3">
            <p class="text-xs text-muted text-center">No conversation selected.</p>
          </div>
          <form id="ticket-reply-form" class="flex gap-2 hidden">
            <input type="text" id="ticket-msg-input" placeholder="Type your message..." required class="flex-1 px-3 py-2 rounded-xl border border-line bg-bg text-fg text-sm focus:outline-none focus:border-brand">
            <button type="submit" class="px-4 py-2 bg-brand text-brand-fg rounded-xl text-sm font-semibold">Send</button>
          </form>
        </div>
      </div>
    </div>
  `;

  // Basic event binding placeholder for interactive loading
  setTimeout(async () => {
    if (!currentUser) return;
    const listEl = containerElement.querySelector('#tickets-list');
    const { data: tickets, error } = await fetchUserTickets(currentUser.id);
    if (error || !tickets || tickets.length === 0) {
      listEl.innerHTML = `<p class="text-xs text-muted">No open tickets found.</p>`;
      return;
    }
    listEl.innerHTML = tickets.map(t => `
      <div class="p-3 rounded-xl border border-line bg-card/60 hover:bg-card cursor-pointer transition" data-ticket-id="${t.id}">
        <div class="flex justify-between items-center text-xs">
          <span class="font-bold text-fg">#${t.ticket_number} — ${t.subject}</span>
          <span class="px-1.5 py-0.5 rounded text-[10px] bg-brand/10 text-brand">${t.status}</span>
        </div>
      </div>
    `).join('');
  }, 300);
}
