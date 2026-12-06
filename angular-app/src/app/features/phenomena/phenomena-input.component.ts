import { CommonModule } from '@angular/common';
import { Component, OnDestroy, effect, inject } from '@angular/core';
import { ObservationApiService } from '../../core/api/observation-api.service';
import { MetraSessionService } from '../../core/session/metra-session.service';
import { ObservationSubmissionIdentityService } from '../../core/session/observation-submission-identity.service';
import { ScopedObservationDraftStore } from '../../core/session/scoped-observation-draft-store.service';
import { FormsModule } from '@angular/forms';

interface PhenomenaDraftData {
  phenomena: LocalPhenomenon[];
  activeId: string | null;
  lastEndedId: string | null;
  elapsedMs: number;
}

interface LocalPhenomenon {
  id: string;
  phenomenon_type: string;
  phenomenon_date: string;
  start_time: string;
  end_time: string;
  start_time_local: string;
  end_time_local: string;
  phenomenon_duration: string;
  phenomenon_status: 'نشطة' | 'منتهية';
  general_notes: string;
  created_at: string;
  capturedAccountId: string | null;
  capturedStationId: string | null;
  submissionState: 'local' | 'submitting' | 'submitted' | 'failed' | 'unknown';
  serverId?: string;
  idempotencyKey?: string;
  submissionError?: string;
}

@Component({
  standalone: true,
  selector: 'metra-phenomena-input',
  imports: [CommonModule, FormsModule],
  template: `
    <div class="page" id="mainContainer" dir="rtl">
      <header class="topbar">
        <div class="brand"><span class="brand-icon"><i class="fa-solid fa-cloud-sun-rain"></i></span><div><h1>نظام تسجيل الظواهر الجوية</h1><p>تسجيل بدء وانتهاء الظواهر الجوية ومتابعتها في الوقت الفعلي</p></div></div>
        <div class="header-actions"><span class="preview-badge"><i class="fa-solid fa-cloud-upload-alt"></i> {{ api.isConfigured ? 'إرسال الخادم متاح بعد الإنهاء' : 'إعداد الخادم غير مكتمل' }}</span><span class="identity-meta">المستخدم: <strong id="currentUser">{{ session.user()?.displayName || session.user()?.email || 'غير مسجل' }}</strong></span><span class="identity-meta">المحطة: <strong id="currentStation">{{ session.activeStationName() || 'غير محددة' }}</strong></span><span>{{ currentDate }} · {{ currentTime }}</span><button type="button" (click)="resetLocalSession()">إعادة ضبط المعاينة</button></div>
      </header>

      <section class="warning">
        <i class="fa-solid fa-triangle-exclamation"></i>
        <div><strong>تسجيل الظاهرة ثم إرسالها للمراجعة</strong><p>يُسجّل المؤقت محلياً أثناء استمرار الظاهرة. بعد إنهائها يمكنك إرسال سجلها المكتمل عبر واجهة الرصد المعتمدة؛ يتطلب ذلك جلسة موثّقة ومحطة مخوّلة وإقرار صحة البيانات. لا يُعدّ السجل محفوظاً حتى يؤكد الخادم ذلك.</p></div>
      </section>

      <section class="warning" *ngIf="activePhenomenon && !activePhenomenonInContext">
        <i class="fa-solid fa-lock"></i>
        <div><strong>يوجد مؤقت مرتبط بسياق آخر</strong><p>لا يمكن عرض تفاصيله أو إنهاؤه من الحساب أو المحطة الحالية. ارجع إلى الحساب والمحطة اللذين بدأ فيهما التسجيل قبل المتابعة.</p></div>
      </section>

      <section class="stats">
        <article><strong id="totalPhenomena">{{ scopedPhenomena.length }}</strong><span>إجمالي الظواهر</span></article>
        <article><strong id="activePhenomena">{{ activeCount }}</strong><span>ظواهر نشطة</span></article>
        <article><strong id="myActivePhenomena">{{ myActiveCount }}</strong><span>ظواهري النشطة</span></article>
        <article><strong id="todayPhenomena">{{ todayCount }}</strong><span>اليوم</span></article>
      </section>

      <section class="panel">
        <h2><i class="fa-solid fa-sliders"></i> التحكم بالظاهرة الحالية</h2>
        <div class="status" [class.running]="activePhenomenonInContext" [class.paused]="isPaused">
          <div><h3 id="currentStatusText">{{ statusText }}</h3><div class="status-detail-row"><span id="statusIndicator" class="status-indicator" [class.active]="!!activePhenomenonInContext" [class.paused]="isPaused"></span><p id="statusDetails">{{ statusDetails }}</p></div></div>
          <div id="durationContainer" class="duration" *ngIf="activePhenomenonInContext"><i class="fa-solid fa-hourglass-half"></i> <span id="currentDuration">{{ currentDuration }}</span></div>
        </div>

        <div class="field">
          <label for="phenomenonType"><i class="fa-solid fa-cloud-showers-heavy"></i> نوع الظاهرة الجوية</label>
          <div class="input-row"><input id="phenomenonType" maxlength="64" [(ngModel)]="phenomenonType" [disabled]="!!activePhenomenonInContext" placeholder="اكتب وصف الظاهرة (مثال: مطر خفيف، عاصفة رعدية، ضباب...)" (keyup.enter)="startPhenomenon()"><button id="suggestBtn" type="button" class="outline" (click)="showSuggestions = !showSuggestions"><i class="fa-solid fa-lightbulb"></i> اقتراحات</button></div>
          <div id="suggestions" class="suggestions" *ngIf="showSuggestions"><button type="button" *ngFor="let suggestion of suggestions" (click)="chooseSuggestion(suggestion)">{{ suggestion }}</button></div>
        </div>

        <div class="controls">
          <div><button id="startBtn" class="start" type="button" (click)="startPhenomenon()" [disabled]="!!activePhenomenon || !phenomenonType.trim()"><i class="fa-solid fa-play-circle"></i> بدء الظاهرة</button><small>بدء تسجيل المؤقت وربط السجل بالحساب والمحطة الحاليين</small></div>
          <div><button id="pauseBtn" class="pause" type="button" (click)="togglePause()" [disabled]="!activePhenomenonInContext"><i [class]="isPaused ? 'fa-solid fa-play-circle' : 'fa-solid fa-pause-circle'"></i> {{ isPaused ? 'استئناف' : 'إيقاف مؤقت' }}</button><small>توقف مؤقت في التسجيل</small></div>
          <div><button id="stopBtn" class="stop" type="button" (click)="stopPhenomenon()" [disabled]="!activePhenomenonInContext"><i class="fa-solid fa-stop-circle"></i> إنهاء الظاهرة</button><small>إنهاء المؤقت ثم إرسال السجل المكتمل</small></div>
        </div>

        <div class="times">
          <input type="hidden" id="startTime" name="startTime" [value]="activePhenomenonInContext?.start_time || lastEndedInContext?.start_time || ''">
          <input type="hidden" id="endTime" name="endTime" [value]="activePhenomenonInContext?.end_time || lastEndedInContext?.end_time || ''">
          <div><label><i class="fa-solid fa-play"></i> وقت البدء (UTC)</label><strong id="startTimeDisplay">{{ activePhenomenonInContext?.start_time || lastEndedInContext?.start_time || '--:--:--' }}</strong></div>
          <div><label><i class="fa-solid fa-stop"></i> وقت الانتهاء (UTC)</label><strong id="endTimeDisplay">{{ activePhenomenonInContext?.end_time || lastEndedInContext?.end_time || '--:--:--' }}</strong></div>
          <div><label><i class="fa-solid fa-play"></i> وقت البدء (محلي)</label><strong id="startTimeLocalDisplay">{{ activePhenomenonInContext?.start_time_local || lastEndedInContext?.start_time_local || '--:--:--' }}</strong></div>
          <div><label><i class="fa-solid fa-stop"></i> وقت الانتهاء (محلي)</label><strong id="endTimeLocalDisplay">{{ activePhenomenonInContext?.end_time_local || lastEndedInContext?.end_time_local || '--:--:--' }}</strong></div>
        </div>

        <div class="field"><label for="notes"><i class="fa-solid fa-comment"></i> ملاحظات إضافية</label><textarea id="notes" rows="3" maxlength="2000" [(ngModel)]="notes" placeholder="ملاحظات حول الظاهرة، شدتها، تأثيرها..."></textarea></div>
        <label class="agreement"><input type="checkbox" [(ngModel)]="responsibilityAgreement"> أقر بصحة بيانات الرصد وأتحمل مسؤولية دقتها قبل إرسالها إلى الخادم.</label>
        <div id="notificationContainer" class="notification-container" aria-live="polite" aria-relevant="additions">
          <div class="notification" *ngFor="let notification of notifications" [class.info]="notification.type === 'info'" [class.success]="notification.type === 'success'" [class.warning]="notification.type === 'warning'" [class.error]="notification.type === 'error'" role="status">
            <span>{{ notification.message }}</span>
            <button type="button" aria-label="إغلاق الإشعار" (click)="dismissNotification(notification.id)">×</button>
          </div>
        </div>
      </section>

      <section class="panel">
        <div class="panel-heading"><h2><i class="fa-solid fa-history"></i> سجل الظواهر الجوية</h2><div><small>آخر تحديث: <span id="lastUpdateTime">{{ lastUpdateTime }}</span></small><button id="refreshBtn" type="button" class="outline" (click)="refreshLocalView()"><i class="fa-solid fa-redo"></i> تحديث</button></div></div>
        <div class="filters">
          <button type="button" *ngFor="let item of filters" [class.selected]="activeFilter === item.value" (click)="setFilter(item.value)">{{ item.label }}</button>
        </div>
        <div id="filterInfo" class="filter-info"><i class="fa-solid fa-filter"></i> <span id="filterInfoText">{{ filterInfo }}</span></div>
        <div id="phenomenaList" class="record-list" *ngIf="visiblePhenomena.length; else empty">
          <article class="record" *ngFor="let item of visiblePhenomena">
            <div class="record-head"><div><h3><i class="fa-solid fa-cloud-rain"></i> {{ item.phenomenon_type }}</h3><span class="status-pill" [class.done]="item.phenomenon_status === 'منتهية'">{{ item.phenomenon_status }}</span><small>{{ item.phenomenon_date }}</small></div><strong>{{ item.phenomenon_duration || currentDurationFor(item) }}</strong></div>
            <div class="record-times"><span>وقت البدء (محلي): {{ item.start_time_local }}</span><span>وقت البدء (UTC): {{ item.start_time }}</span><span>وقت الانتهاء (محلي): {{ item.end_time_local || '--:--:--' }}</span><span>وقت الانتهاء (UTC): {{ item.end_time || '--:--:--' }}</span></div>
            <p *ngIf="item.general_notes">{{ item.general_notes }}</p>
            <div class="record-submit" *ngIf="item.phenomenon_status === 'منتهية'">
              <small [class.submitted-label]="item.submissionState === 'submitted'" [class.failed-label]="item.submissionState === 'failed' || item.submissionState === 'unknown'">{{ submissionStateLabel(item) }}</small>
              <button type="button" (click)="submitPhenomenon(item)" [disabled]="item.submissionState === 'submitting' || item.submissionState === 'submitted'">{{ item.submissionState === 'submitting' ? 'جارٍ الإرسال...' : item.submissionState === 'submitted' ? 'تم الحفظ' : item.submissionState === 'failed' || item.submissionState === 'unknown' ? 'إعادة محاولة آمنة' : 'إرسال للمراجعة' }}</button>
              <small *ngIf="item.submissionError" class="failed-label">{{ item.submissionError }}</small>
              <small *ngIf="item.serverId">رقم السجل: {{ item.serverId }}</small>
            </div>
            <small class="local-label" *ngIf="item.submissionState !== 'submitted'">السجل محلي حتى يؤكد الخادم نجاح الإرسال</small>
          </article>
        </div>
        <ng-template #empty><div id="emptyState" class="empty"><i class="fa-solid fa-cloud"></i><h3>لا توجد ظواهر مسجلة في محطتك</h3><p>لا توجد سجلات في معاينة الجلسة الحالية. بعد ربط مصدر البيانات ستظهر ظواهر المحطة هنا.</p><button id="startFirstBtn" type="button" (click)="focusPhenomenonType()">ابدأ تسجيل أول ظاهرة</button></div></ng-template>
      </section>

      <section id="stationStats" class="station-stats"><h2><i class="fa-solid fa-chart-pie"></i> إحصائيات تقارير المحطة اليوم</h2><p>إحصائيات المحطة غير متاحة حتى ربط مصدر البيانات المعتمد.</p><div id="statsGrid" class="stats-grid"><span>التقارير الساعية: <span id="count-hourly">—</span></span><span>درجات حرارة التربة: <span id="count-soil">—</span></span><span>التقارير الزراعية: <span id="count-agri">—</span></span><span>التقارير المناخية: <span id="count-climate">—</span></span><span>التقارير اليومية: <span id="count-daily">—</span></span><span>تقارير هطول الأمطار: <span id="count-rain">—</span></span></div></section>
    </div>
  `,
  styles: [`
    .page{max-width:1400px;margin:0 auto;color:#2c3e50;font-family:'Tajawal','Segoe UI',Tahoma,Arial,sans-serif}.topbar{background:linear-gradient(135deg,#3498db,#2c3e50);color:#fff;padding:18px 22px;border-radius:10px;margin-bottom:18px;display:flex;justify-content:space-between;align-items:center;gap:15px;flex-wrap:wrap}.brand{display:flex;align-items:center;gap:13px}.brand-icon{width:52px;height:52px;background:#fff;color:#3498db;border-radius:50%;display:grid;place-items:center;font-size:25px}.brand h1{font-size:1.25rem;margin:0}.brand p{margin:4px 0 0;opacity:.85}.header-actions{display:flex;align-items:center;gap:12px;flex-wrap:wrap;font-size:.85rem}.identity-meta{white-space:nowrap}.identity-meta strong{font-weight:700}.header-actions button{border:1px solid #ffffff80;background:transparent;color:#fff;border-radius:6px;padding:7px 10px}.preview-badge{background:#fff3cd;color:#795600;border-radius:20px;padding:6px 11px;font-weight:700}.warning{display:flex;gap:14px;background:#fff8e9;border-right:5px solid #f39c12;border-radius:8px;padding:14px 17px;margin-bottom:18px;color:#75520e}.warning>i{font-size:22px;padding-top:3px}.warning p{margin:5px 0 0;line-height:1.7}.stats{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px;margin-bottom:18px}.stats article{background:#fff;border-radius:9px;box-shadow:0 3px 10px #0000000d;padding:16px;text-align:center;display:grid;gap:5px}.stats strong{font-size:1.8rem;color:#2980b9}.stats span{font-size:.9rem;color:#71808a}.panel{background:#fff;border-radius:10px;padding:22px;margin-bottom:20px;box-shadow:0 4px 12px #0000000c}.panel h2,.station-stats h2{font-size:1.2rem;margin:0 0 18px;color:#2c3e50}.panel h2 i,.station-stats h2 i{color:#3498db;margin-left:8px}.status{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:15px 17px;background:#f8f9fa;border-radius:8px;border-right:4px solid #95a5a6;margin-bottom:22px}.status.running{border-color:#27ae60}.status.paused{border-color:#f39c12}.status-detail-row{display:flex;align-items:center;gap:9px}.status-detail-row p{margin:0}.status-indicator{display:inline-block;width:11px;height:11px;flex:0 0 11px;border-radius:50%;background:#95a5a6}.status-indicator.active{background:#27ae60;animation:pulse 2s infinite}.status-indicator.paused{background:#f39c12;animation:none}@keyframes pulse{0%,100%{opacity:1}50%{opacity:.45}}.status h3{font-size:1.05rem;margin:0 0 5px}.status p{margin:0;color:#7f8c8d;font-size:.88rem}.duration{font-family:monospace;font-size:1.25rem;font-weight:700;background:#eaf5fc;padding:8px 13px;border-radius:7px}.field{margin:18px 0}.field label{display:block;font-weight:700;margin-bottom:8px}.field label i{color:#3498db;margin-left:5px}.input-row{display:flex;gap:8px}.field input,.field textarea{width:100%;box-sizing:border-box;border:1px solid #ced4da;border-radius:6px;padding:11px 13px;font:inherit;background:#fff;color:#34495e}.field input:focus,.field textarea:focus{outline:2px solid #3498db30;border-color:#3498db}.outline{border:1px solid #6c757d;color:#56616b;background:#fff;border-radius:6px;padding:9px 13px;white-space:nowrap}.suggestions{display:flex;flex-wrap:wrap;gap:8px;margin-top:10px}.suggestions button{border:0;background:#6c757d;color:white;border-radius:16px;padding:6px 12px;cursor:pointer}.controls{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}.controls>div{display:grid;gap:6px}.controls button{border:0;border-radius:7px;padding:12px;color:white;font:inherit;font-weight:700;cursor:pointer}.controls button:disabled{opacity:.45;cursor:not-allowed}.start{background:#27ae60}.pause{background:#f39c12}.stop{background:#e74c3c}.controls small{text-align:center;color:#7f8c8d}.times{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px;margin:22px 0;padding:16px;background:#f8f9fa;border-radius:8px}.times>div{display:flex;justify-content:space-between;align-items:center;gap:8px}.times label{font-size:.9rem;color:#52616b}.times label i{color:#3498db;margin-left:5px}.times strong{font-family:monospace;color:#2c3e50}.notification-container{display:grid;gap:8px;margin-top:12px}.notification{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:10px 12px;border-radius:6px;border-right:4px solid #3498db;background:#eef7fc;color:#2874a6}.notification.success{border-color:#27ae60;background:#eafaf1;color:#196f3d}.notification.warning{border-color:#f39c12;background:#fff8e9;color:#75520e}.notification.error{border-color:#e74c3c;background:#fdedec;color:#922b21}.notification button{border:0;background:transparent;color:inherit;font-size:1.2rem;cursor:pointer}.panel-heading{display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap}.panel-heading h2{margin:0}.panel-heading>div{display:flex;align-items:center;gap:10px}.panel-heading small{color:#7f8c8d}.filters{display:flex;flex-wrap:wrap;gap:8px;margin:18px 0 12px}.filters button{background:#fff;border:1px solid #3498db;color:#2980b9;border-radius:6px;padding:8px 13px;font:inherit}.filters button.selected{background:#3498db;color:#fff}.filter-info{background:#eaf5fc;color:#2874a6;border-radius:6px;padding:10px 13px;margin-bottom:14px}.record-list{display:grid;gap:12px}.record{border:1px solid #e4e9ed;border-radius:8px;padding:15px}.record-head{display:flex;justify-content:space-between;gap:12px;align-items:center}.record-head>div{display:flex;align-items:center;gap:12px;flex-wrap:wrap}.record h3{font-size:1rem;margin:0}.record h3 i{color:#3498db}.record-head>strong{font-family:monospace}.status-pill{background:#d5f5e3;color:#196f3d;padding:4px 10px;border-radius:16px;font-size:.8rem}.status-pill.done{background:#fadbd8;color:#922b21}.record-times{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px;margin:14px 0;font-size:.88rem;color:#56616b}.local-label{color:#9a6b17}.agreement{display:flex;align-items:flex-start;gap:9px;margin:16px 0;color:#46545f;font-size:.9rem}.agreement input{margin-top:4px}.record-submit{display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin:12px 0}.record-submit button{border:0;border-radius:6px;padding:8px 13px;background:#287caf;color:#fff;font:inherit;cursor:pointer}.record-submit button:disabled{opacity:.5;cursor:not-allowed}.submitted-label{color:#218348}.failed-label{color:#b45309}.empty{text-align:center;padding:35px 15px;color:#7f8c8d}.empty>i{font-size:2.8rem;color:#bdc3c7}.empty h3{margin:12px 0 6px;color:#56616b}.empty button{border:0;background:#3498db;color:#fff;border-radius:6px;padding:9px 15px}.station-stats{background:#34495e;color:#fff;border-radius:10px;padding:20px}.station-stats h2{color:#fff}.station-stats h2 i{color:#5dade2}.station-stats p{color:#d5dce2}.stats-grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}.stats-grid span{background:#ffffff12;border-radius:6px;padding:10px;font-size:.88rem}@media(max-width:850px){.stats{grid-template-columns:repeat(2,minmax(0,1fr))}.controls{grid-template-columns:1fr}.times{grid-template-columns:1fr}.record-times{grid-template-columns:1fr}.stats-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}@media(max-width:560px){.panel{padding:15px}.stats{gap:8px}.stats article{padding:11px}.input-row{flex-direction:column}.header-actions{font-size:.78rem}.record-head{align-items:flex-start;flex-direction:column}}
  `]
})
export class PhenomenaInputComponent implements OnDestroy {
  readonly suggestions = ['مطر خفيف', 'عاصفة رعدية', 'رذاذ', 'ثلج', 'ضباب', 'عاصفة ترابية', 'برد', 'رياح قوية'];
  readonly filters = [
    { value: 'all', label: 'الكل' },
    { value: 'active', label: 'النشطة' },
    { value: 'ended', label: 'المنتهية' },
    { value: 'my', label: 'ظواهري' },
    { value: 'today', label: 'اليوم' }
  ];
  readonly api = inject(ObservationApiService);
  readonly session = inject(MetraSessionService);
  readonly submissionIdentities = inject(ObservationSubmissionIdentityService);
  private readonly draftStore = inject(ScopedObservationDraftStore);
  private loadedScope: { accountId: string; stationId: string; kind: string } | null = null;
  phenomenonType = '';
  notes = '';
  responsibilityAgreement = false;
  showSuggestions = false;
  phenomena: LocalPhenomenon[] = [];
  activePhenomenon: LocalPhenomenon | null = null;
  lastEnded: LocalPhenomenon | null = null;
  isPaused = false;
  currentDuration = '00:00:00';
  currentDate = '';
  currentTime = '';
  lastUpdateTime = '--:--';
  activeFilter = 'all';
  notifications: Array<{ id: number; message: string; type: 'info' | 'success' | 'warning' | 'error' }> = [];
  private notificationSequence = 0;
  private notificationTimers = new Map<number, ReturnType<typeof setTimeout>>();
  private startedAt = 0;
  private accumulatedDurationMs = 0;
  private timer: ReturnType<typeof setInterval> | null = null;
  private clock: ReturnType<typeof setInterval> | null = null;

  constructor() {
    this.updateClock();
    this.clock = setInterval(() => this.updateClock(), 1000);
    this.restoreCurrentScope();
    let lastGeneration = this.session.getGeneration();
    effect(() => {
      const generation = this.session.requestGeneration();
      if (generation === lastGeneration) return;
      lastGeneration = generation;
      this.pauseAndPersistLoadedScope();
      if (this.timer) clearInterval(this.timer);
      this.timer = null;
      this.activePhenomenon = null;
      this.lastEnded = null;
      this.isPaused = false;
      this.currentDuration = '00:00:00';
      this.startedAt = 0;
      this.accumulatedDurationMs = 0;
      this.restoreCurrentScope();
    });
  }

  ngOnDestroy(): void {
    this.pauseAndPersistLoadedScope();
    if (this.timer) clearInterval(this.timer);
    if (this.clock) clearInterval(this.clock);
    this.notificationTimers.forEach(timer => clearTimeout(timer));
    this.notificationTimers.clear();
  }

  private currentDraftScope() {
    const accountId = this.session.user()?.userId;
    const stationId = this.session.activeStationId();
    return accountId && stationId ? { accountId, stationId, kind: 'phenomena' } : null;
  }

  private sameScope(item: LocalPhenomenon, scope: { accountId: string; stationId: string }): boolean {
    return item.capturedAccountId === scope.accountId && item.capturedStationId === scope.stationId;
  }

  private persistScope(scope: { accountId: string; stationId: string; kind: string }): void {
    const items = this.phenomena.filter(item => this.sameScope(item, scope));
    const active = this.activePhenomenon && this.sameScope(this.activePhenomenon, scope) ? this.activePhenomenon : null;
    const lastEnded = this.lastEnded && this.sameScope(this.lastEnded, scope) ? this.lastEnded : null;
    const elapsedMs = active
      ? this.accumulatedDurationMs + (this.isPaused ? 0 : Math.max(0, Date.now() - this.startedAt))
      : 0;
    this.draftStore.save<PhenomenaDraftData>(scope, {
      phenomena: items,
      activeId: active?.id ?? null,
      lastEndedId: lastEnded?.id ?? null,
      elapsedMs
    });
  }

  private persistLoadedScope(): void {
    if (this.loadedScope) this.persistScope(this.loadedScope);
  }

  private persistItemScope(item: LocalPhenomenon): void {
    if (item.capturedAccountId && item.capturedStationId) {
      this.persistScope({ accountId: item.capturedAccountId, stationId: item.capturedStationId, kind: 'phenomena' });
    }
  }

  private pauseAndPersistLoadedScope(): void {
    const active = this.activePhenomenon;
    if (active && this.loadedScope && this.sameScope(active, this.loadedScope) && !this.isPaused) {
      this.accumulatedDurationMs += Math.max(0, Date.now() - this.startedAt);
      this.isPaused = true;
      this.currentDuration = this.formatDuration(this.accumulatedDurationMs);
    }
    this.persistLoadedScope();
  }

  private restoreCurrentScope(): void {
    const scope = this.currentDraftScope();
    this.loadedScope = scope;
    if (!scope) return;
    const draft = this.draftStore.load<PhenomenaDraftData>(scope);
    if (!draft || !Array.isArray(draft.phenomena)) return;
    const validStates = ['local', 'submitting', 'submitted', 'failed', 'unknown'];
    const items = draft.phenomena.filter(item => !!item &&
      typeof item.id === 'string' && typeof item.phenomenon_type === 'string' &&
      item.capturedAccountId === scope.accountId && item.capturedStationId === scope.stationId &&
      ['نشطة', 'منتهية'].includes(item.phenomenon_status) && validStates.includes(item.submissionState));
    for (const item of items) {
      if (item.submissionState === 'submitting') {
        item.submissionState = 'unknown';
        item.submissionError = 'انتهت جلسة المتصفح أثناء الإرسال؛ أعد المحاولة بالمفتاح نفسه لتجنب التكرار.';
      }
    }
    this.phenomena = this.phenomena.filter(item => !this.sameScope(item, scope)).concat(items);
    this.activePhenomenon = items.find(item => item.id === draft.activeId && item.phenomenon_status === 'نشطة') ?? null;
    this.lastEnded = items.find(item => item.id === draft.lastEndedId && item.phenomenon_status === 'منتهية') ?? null;
    this.accumulatedDurationMs = this.activePhenomenon && Number.isFinite(draft.elapsedMs) ? Math.max(0, draft.elapsedMs) : 0;
    this.isPaused = !!this.activePhenomenon;
    this.currentDuration = this.activePhenomenon ? this.formatDuration(this.accumulatedDurationMs) : this.lastEnded?.phenomenon_duration || '00:00:00';
    if (items.some(item => item.submissionState === 'unknown')) this.persistLoadedScope();
  }

  get scopedPhenomena(): LocalPhenomenon[] {
    const accountId = this.session.user()?.userId ?? null;
    const stationId = this.session.activeStationId();
    return this.phenomena.filter(p => p.capturedAccountId === accountId && p.capturedStationId === stationId);
  }
  get activePhenomenonInContext(): LocalPhenomenon | null {
    const item = this.activePhenomenon;
    return item && item.capturedAccountId === (this.session.user()?.userId ?? null) &&
      item.capturedStationId === this.session.activeStationId() ? item : null;
  }
  get lastEndedInContext(): LocalPhenomenon | null {
    const item = this.lastEnded;
    return item && item.capturedAccountId === (this.session.user()?.userId ?? null) &&
      item.capturedStationId === this.session.activeStationId() ? item : null;
  }
  get activeCount(): number { return this.scopedPhenomena.filter(p => p.phenomenon_status === 'نشطة').length; }
  get myActiveCount(): number {
    const accountId = this.session.user()?.userId;
    return accountId ? this.scopedPhenomena.filter(p => p.capturedAccountId === accountId && p.phenomenon_status === 'نشطة').length : 0;
  }
  get todayCount(): number { const today = new Date().toISOString().slice(0, 10); return this.scopedPhenomena.filter(p => p.phenomenon_date === today).length; }
  get statusText(): string {
    const active = this.activePhenomenonInContext;
    if (!active) return 'لا توجد ظاهرة نشطة حالياً في هذا الحساب والمحطة';
    return this.isPaused ? `تم إيقاف تسجيل الظاهرة مؤقتاً: ${active.phenomenon_type}` : `جاري تسجيل الظاهرة: ${active.phenomenon_type}`;
  }
  get statusDetails(): string {
    if (!this.activePhenomenonInContext) return 'قم ببدء ظاهرة جديدة';
    return this.isPaused ? 'تم تعليق احتساب المدة حتى استئناف التسجيل' : 'يتم احتساب المدة في المعاينة المحلية';
  }
  get visiblePhenomena(): LocalPhenomenon[] {
    const accountId = this.session.user()?.userId ?? null;
    const stationId = this.session.activeStationId();
    return this.phenomena.filter(p => p.capturedAccountId === accountId && p.capturedStationId === stationId).filter(p => {
      switch (this.activeFilter) {
        case 'active': return p.phenomenon_status === 'نشطة';
        case 'ended': return p.phenomenon_status === 'منتهية';
        case 'my': return !!accountId && p.capturedAccountId === accountId;
        case 'today': return p.phenomenon_date === new Date().toISOString().slice(0, 10);
        default: return true;
      }
    });
  }
  get filterInfo(): string {
    const labels: Record<string, string> = { all: 'جاري عرض سجلات الحساب والمحطة الحالية؛ السجلات غير المرسلة محلية فقط', active: 'جاري عرض الظواهر النشطة في سياق الحساب والمحطة الحاليين', ended: 'جاري عرض الظواهر المنتهية في سياق الحساب والمحطة الحاليين', my: 'جاري عرض الظواهر التي بدأها المستخدم الحالي', today: 'جاري عرض ظواهر اليوم حسب تاريخ UTC' };
    return labels[this.activeFilter];
  }

  private updateClock(): void {
    const now = new Date();
    this.currentDate = this.localDate();
    this.currentTime = now.toLocaleTimeString('en-GB', { hour12: false });
  }
  private localDate(): string {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
  }
  private localTime(): string {
    const now = new Date();
    return `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}:${String(now.getSeconds()).padStart(2, '0')}`;
  }
  private formatDuration(ms: number): string {
    const seconds = Math.max(0, Math.floor(ms / 1000));
    const h = Math.floor(seconds / 3600), m = Math.floor((seconds % 3600) / 60), s = seconds % 60;
    return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
  }
  startPhenomenon(): void {
    const type = this.phenomenonType.trim();
    if (!type) return;
    if (this.activePhenomenon) {
      this.showNotification('يوجد تسجيل نشط مرتبط بحساب أو محطة أخرى؛ أعد اختيار سياقه الأصلي لإنهائه قبل بدء تسجيل جديد.', 'warning');
      return;
    }
    const now = new Date();
    const local = this.localTime();
    const capturedAccountId = this.session.user()?.userId ?? null;
    const capturedStationId = this.session.activeStationId();
    this.startedAt = now.getTime();
    this.accumulatedDurationMs = 0;
    this.isPaused = false;
    this.currentDuration = '00:00:00';
    this.activePhenomenon = {
      id: `local_${now.getTime()}`,
      phenomenon_type: type,
      phenomenon_date: now.toISOString().slice(0, 10),
      start_time: now.toISOString().slice(11, 19),
      end_time: '',
      start_time_local: local,
      end_time_local: '',
      phenomenon_duration: '',
      phenomenon_status: 'نشطة',
      general_notes: this.notes.trim(),
      created_at: now.toISOString(),
      capturedAccountId,
      capturedStationId,
      submissionState: 'local'
    };
    this.phenomena = [this.activePhenomenon, ...this.phenomena];
    this.persistLoadedScope();
    this.showNotification(capturedAccountId && capturedStationId
      ? 'بدأ تسجيل الظاهرة. سيبقى محلياً حتى تنهيه وتؤكد إرساله.'
      : 'بدأت المعاينة المحلية؛ يلزم تسجيل الدخول واختيار محطة مخوّلة للإرسال.', 'info');
    this.showSuggestions = false;
    this.lastUpdateTime = this.currentTime;
    this.timer = setInterval(() => this.updateDuration(), 1000);
  }
  togglePause(): void {
    if (!this.activePhenomenonInContext) return;
    if (this.isPaused) {
      this.startedAt = Date.now();
      this.isPaused = false;
      if (!this.timer) this.timer = setInterval(() => this.updateDuration(), 1000);
    } else {
      this.accumulatedDurationMs += Date.now() - this.startedAt;
      this.isPaused = true;
      if (this.timer) clearInterval(this.timer);
      this.timer = null;
    }
    this.showNotification(this.isPaused ? 'تم إيقاف تسجيل الظاهرة مؤقتاً' : 'تم استئناف تسجيل الظاهرة', this.isPaused ? 'warning' : 'info');
    this.updateDuration();
    this.persistLoadedScope();
  }
  stopPhenomenon(): void {
    const active = this.activePhenomenonInContext;
    if (!active) return;
    const now = new Date();
    const local = this.localTime();
    const elapsed = this.accumulatedDurationMs + (this.isPaused ? 0 : now.getTime() - this.startedAt);
    const ended: LocalPhenomenon = {
      ...active,
      end_time: now.toISOString().slice(11, 19),
      end_time_local: local,
      phenomenon_duration: this.formatDuration(elapsed),
      phenomenon_status: 'منتهية',
      general_notes: this.notes.trim()
    };
    this.phenomena = this.phenomena.map(p => p.id === ended.id ? ended : p);
    this.lastEnded = ended;
    this.activePhenomenon = null;
    this.isPaused = false;
    if (this.timer) clearInterval(this.timer);
    this.timer = null;
    this.currentDuration = ended.phenomenon_duration;
    this.showNotification('انتهى تسجيل الظاهرة محلياً. أرسل السجل المكتمل إلى الخادم لتأكيد حفظه.', 'info');
    this.lastUpdateTime = this.currentTime;
    this.persistLoadedScope();
  }
  async submitPhenomenon(item: LocalPhenomenon): Promise<void> {
    if (item.phenomenon_status !== 'منتهية' || item.submissionState === 'submitting' || item.submissionState === 'submitted') return;
    if (!this.responsibilityAgreement) {
      item.submissionError = 'يجب تأكيد الإقرار بصحة البيانات قبل الإرسال.';
      this.showNotification(item.submissionError, 'warning');
      return;
    }
    if (!this.api.isConfigured) {
      item.submissionError = 'إعدادات API أو Supabase غير مكتملة؛ لم يتم إرسال السجل.';
      item.submissionState = 'failed';
      return;
    }
    const accountId = item.capturedAccountId;
    const stationId = item.capturedStationId;
    if (!accountId || !stationId) {
      item.submissionError = 'لم يكن هناك حساب موثّق ومحطة نشطة عند بدء الظاهرة؛ لا يمكن إسنادها إلى سياق آخر.';
      item.submissionState = 'failed';
      return;
    }
    if (this.session.user()?.userId !== accountId || this.session.activeStationId() !== stationId) {
      item.submissionError = 'الحساب أو المحطة الحالية لا يطابقان السياق الذي بدأ فيه الرصد؛ أُوقف الإرسال لحماية عزل البيانات.';
      item.submissionState = 'failed';
      return;
    }
    // The current server contract stores start/end times on one UTC date only.
    if (item.end_time < item.start_time) {
      item.submissionError = 'لا يدعم عقد الخادم الحالي ظاهرة تمتد عبر منتصف الليل في سجل واحد؛ احتفظنا بها محلياً دون إرسال غير صحيح.';
      item.submissionState = 'failed';
      return;
    }
    const payload = {
      phenomenonType: item.phenomenon_type,
      phenomenonDate: item.phenomenon_date,
      startTime: item.start_time,
      endTime: item.end_time,
      generalNotes: item.general_notes,
      responsibilityAgreement: true
    };
    const observedAt = item.created_at;
    const fingerprint = JSON.stringify({ accountId, stationId, observationType: 'phenomenon', observedAt, payload });
    const idempotencyKey = item.idempotencyKey ?? this.submissionIdentities.getOrCreate(fingerprint);
    item.idempotencyKey = idempotencyKey;
    const submissionGeneration = this.session.getGeneration();
    item.submissionState = 'submitting';
    item.submissionError = undefined;
    this.persistItemScope(item);
    try {
      const result = await this.api.submitObservationForUser(stationId, {
        idempotencyKey, observationType: 'phenomenon', observedAt, payload, submit: true
      }, accountId);
      const id = result && typeof result === 'object' && 'id' in result
        ? String((result as { id: unknown }).id) : '';
      if (!id) throw new Error('استجابة الخادم لا تحتوي معرّف السجل المحفوظ.');
      if (!this.session.isGenerationCurrent(submissionGeneration) ||
          this.session.user()?.userId !== accountId || this.session.activeStationId() !== stationId) {
        item.submissionState = 'unknown';
        item.submissionError = 'وصل رد الخادم بعد تغيير السياق؛ يمكن إعادة المحاولة لاحقاً بالمفتاح نفسه بعد العودة إلى الحساب والمحطة الأصليين.';
        this.persistItemScope(item);
        return;
      }
      this.submissionIdentities.retire(fingerprint);
      item.idempotencyKey = undefined;
      item.serverId = id;
      item.submissionState = 'submitted';
      this.showNotification('أكد الخادم حفظ الظاهرة وإرسالها للمراجعة. رقم السجل: ' + id, 'success');
      this.persistItemScope(item);
    } catch (error) {
      item.submissionState = 'failed';
      item.submissionError = error instanceof Error ? error.message : 'تعذر تأكيد حفظ الظاهرة.';
      this.persistItemScope(item);
      if (this.session.isGenerationCurrent(submissionGeneration) &&
          this.session.user()?.userId === accountId && this.session.activeStationId() === stationId) {
        this.showNotification('لم يتم تأكيد الحفظ؛ يمكنك إعادة المحاولة بنفس مفتاح منع التكرار. ' + item.submissionError, 'error');
      }
    }
  }

  submissionStateLabel(item: LocalPhenomenon): string {
    switch (item.submissionState) {
      case 'submitted': return 'محفوظ في الخادم';
      case 'submitting': return 'جارٍ الإرسال إلى الخادم';
      case 'failed': return 'لم يؤكد الخادم الحفظ';
      case 'unknown': return 'النتيجة غير مؤكدة؛ أعد المحاولة بالمفتاح نفسه لمنع التكرار';
      default: return 'محلي — لم يُرسل بعد';
    }
  }

  private updateDuration(): void {
    if (!this.activePhenomenon) return;
    const runningDuration = this.isPaused ? 0 : Date.now() - this.startedAt;
    this.currentDuration = this.formatDuration(this.accumulatedDurationMs + runningDuration);
    this.persistLoadedScope();
  }
  showNotification(message: string, type: 'info' | 'success' | 'warning' | 'error' = 'info'): void {
    const id = ++this.notificationSequence;
    this.notifications = [...this.notifications, { id, message, type }];
    const timer = setTimeout(() => this.dismissNotification(id), 5000);
    this.notificationTimers.set(id, timer);
  }

  dismissNotification(id: number): void {
    const timer = this.notificationTimers.get(id);
    if (timer) clearTimeout(timer);
    this.notificationTimers.delete(id);
    this.notifications = this.notifications.filter(item => item.id !== id);
  }

  chooseSuggestion(value: string): void { this.phenomenonType = value; this.showSuggestions = false; }
  setFilter(value: string): void { this.activeFilter = value; }
  refreshLocalView(): void { this.lastUpdateTime = this.currentTime; this.showNotification('تم تحديث السجلات المحلية المعروضة؛ لم يتم تحميل أرشيف الخادم في هذه الشاشة.', 'info'); }
  resetLocalSession(): void {
    const scoped = this.scopedPhenomena;
    this.phenomena = this.phenomena.filter(item => !scoped.includes(item));
    const scope = this.currentDraftScope();
    if (scope) this.draftStore.remove(scope);
    if (this.activePhenomenonInContext) {
      if (this.timer) clearInterval(this.timer);
      this.timer = null;
      this.activePhenomenon = null;
      this.isPaused = false;
      this.currentDuration = '00:00:00';
      this.startedAt = 0;
      this.accumulatedDurationMs = 0;
    }
    if (this.lastEndedInContext) this.lastEnded = null;
    this.responsibilityAgreement = false;
    this.showNotification('تمت إعادة ضبط سجلات المعاينة التابعة للحساب والمحطة الحاليين فقط.', 'info');
  }
  focusPhenomenonType(): void { document.getElementById('phenomenonType')?.focus(); }
  currentDurationFor(item: LocalPhenomenon): string {
    return item.id === this.activePhenomenonInContext?.id ? this.currentDuration : item.phenomenon_duration || '00:00:00';
  }
}
