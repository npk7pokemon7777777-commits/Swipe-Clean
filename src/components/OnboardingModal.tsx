import { useState } from 'react';
import { FolderLock, ShieldCheck, Layers } from 'lucide-react';

interface OnboardingModalProps {
  onComplete: () => void;
}

const SLIDES = [
  {
    icon: Layers,
    accent: 'text-emerald-500 bg-emerald-500/10 border-emerald-500/30',
    title: 'Swipe to Clean Storage',
    body: 'Review photos, videos, audio, documents, and downloads one card at a time. Swipe right to keep, left to queue for deletion, or up to skip for later.',
  },
  {
    icon: ShieldCheck,
    accent: 'text-blue-500 bg-blue-500/10 border-blue-500/30',
    title: 'Two-Step Safety Net',
    body: 'Swiping left never deletes immediately. Queued files wait on the Review screen until you confirm, then rest safely in the 30-day Recycle Bin.',
  },
  {
    icon: FolderLock,
    accent: 'text-amber-500 bg-amber-500/10 border-amber-500/30',
    title: '100% Private & Offline',
    body: 'Zero network permissions, no ads, and no telemetry. Duplicate SHA-1 matching and perceptual photo grouping run locally on your Android device.',
  },
];

export function OnboardingModal({ onComplete }: OnboardingModalProps) {
  const [step, setStep] = useState(0);
  const slide = SLIDES[step];
  const Icon = slide.icon;

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Welcome to SwipeClean"
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 backdrop-blur-sm p-4"
    >
      <div className="w-full max-w-md rounded-3xl bg-white dark:bg-[#131922] border border-slate-200 dark:border-slate-800 p-6 sm:p-8 shadow-2xl">
        <div className="flex items-center justify-between mb-6">
          <span className="text-xs font-medium text-slate-500 dark:text-slate-400 tabular-nums">
            {step + 1} of {SLIDES.length}
          </span>
          <button
            type="button"
            onClick={onComplete}
            className="min-h-[44px] px-3 text-sm font-medium text-slate-600 dark:text-slate-300 hover:text-slate-900 dark:hover:text-white transition-colors"
          >
            Skip intro
          </button>
        </div>

        <div className="flex flex-col items-center text-center py-4">
          <div className={`w-20 h-20 rounded-2xl border flex items-center justify-center mb-6 ${slide.accent}`}>
            <Icon className="w-10 h-10" />
          </div>
          <h2 className="text-2xl font-bold tracking-tight text-slate-900 dark:text-slate-100 mb-3">
            {slide.title}
          </h2>
          <p className="text-sm sm:text-base text-slate-600 dark:text-slate-400 leading-relaxed">
            {slide.body}
          </p>
        </div>

        <div className="flex items-center justify-between mt-8 pt-4 border-t border-slate-200 dark:border-slate-800">
          <div className="flex items-center gap-2">
            {SLIDES.map((s, idx) => (
              <button
                key={s.title}
                type="button"
                aria-label={`Slide ${idx + 1}`}
                onClick={() => setStep(idx)}
                className={`h-2 rounded-full transition-all ${
                  idx === step ? 'w-6 bg-emerald-500' : 'w-2 bg-slate-300 dark:bg-slate-700'
                }`}
              />
            ))}
          </div>
          <button
            type="button"
            onClick={() => (step < SLIDES.length - 1 ? setStep(step + 1) : onComplete())}
            className="min-h-[44px] px-6 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-sm font-semibold transition-colors whitespace-nowrap"
          >
            {step === SLIDES.length - 1 ? 'Get Started' : 'Next'}
          </button>
        </div>
      </div>
    </div>
  );
}
