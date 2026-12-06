import { Component, inject, OnInit } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { MetraSessionService } from './metra-session.service';
import { StationDirectoryItem } from '../api/observation-api.service';

@Component({
  selector: 'metra-station-selector',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="station-selector" [class.loading]="session.loading()">
      <label for="activeStationSelect">
        <i class="fa-solid fa-location-dot"></i>
        المحطة النشطة
      </label>

      @if (session.error()) {
        <div class="error-msg" role="alert">{{ session.error() }}</div>
      }

      @if (!session.isAuthenticated()) {
        <p class="hint">سجّل الدخول أولاً لعرض المحطات المتاحة.</p>
      } @else if (session.stations().length === 0 && !session.loading()) {
        <p class="hint">لا توجد محطات متاحة حالياً أو لم يُضبط اتصال API.</p>
      } @else {
        <select
          id="activeStationSelect"
          [ngModel]="selectedId"
          (ngModelChange)="onStationChange($event)"
          [disabled]="session.loading()"
          aria-label="اختيار المحطة النشطة"
        >
          <option value="">— اختر محطة —</option>
          @for (st of session.stations(); track st.id) {
            <option [value]="st.id">
              {{ st.name_ar || st.name_en || st.local_station_code || st.id }}
              @if (st.local_station_code) { ({{ st.local_station_code }}) }
            </option>
          }
        </select>
      }

      @if (session.activeStationName()) {
        <div class="current" aria-live="polite">
          <strong>المحطة الحالية:</strong> {{ session.activeStationName() }}
        </div>
      }
    </div>
  `,
  styles: [`
    .station-selector {
      background: rgba(255,255,255,0.07);
      border-radius: 10px;
      padding: 12px 14px;
      margin: 0 15px 16px;
      border-right: 4px solid #1abc9c;
    }
    label {
      display: flex;
      align-items: center;
      gap: 8px;
      font-size: 12px;
      font-weight: 700;
      color: rgba(255,255,255,0.85);
      margin-bottom: 8px;
    }
    select {
      width: 100%;
      padding: 8px 10px;
      border-radius: 6px;
      border: 1px solid rgba(255,255,255,0.25);
      background: #1e2a36;
      color: #ecf0f1;
      font: inherit;
      font-size: 13px;
    }
    select:disabled { opacity: 0.6; }
    .hint, .error-msg {
      font-size: 11px;
      margin: 6px 0 0;
      opacity: 0.85;
    }
    .error-msg { color: #f5b7b1; }
    .current {
      margin-top: 8px;
      font-size: 11px;
      color: #a3e4d7;
    }
    .loading { opacity: 0.75; }
  `]
})
export class StationSelectorComponent implements OnInit {
  readonly session = inject(MetraSessionService);
  selectedId = '';

  ngOnInit(): void {
    // Keep select in sync with signal
    const current = this.session.activeStationId();
    this.selectedId = current ?? '';
  }

  onStationChange(id: string): void {
    if (!id) {
      this.session.setActiveStation(null);
      this.selectedId = '';
      return;
    }
    const station = this.session.stations().find(s => s.id === id) ?? null;
    // Setting a new station automatically increments generation and clears previous context
    this.session.setActiveStation(station);
    this.selectedId = id;
  }
}
