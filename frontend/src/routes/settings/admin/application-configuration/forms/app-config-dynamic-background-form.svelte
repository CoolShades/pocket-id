<script lang="ts">
	// Fork: settings for the dynamic sign-in background, ported to v3's settings cards (2026-12-12)
	import DynamicBackground from '#lib/components/dynamic-background/dynamic-background.svelte';
	import {
		DEFAULT_CONFIG,
		THEMES,
		THEME_NAMES,
		type ColorMode,
		type DynamicBackgroundConfig
	} from '#lib/components/dynamic-background/themes.ts';
	import SettingRow from '#lib/components/setting-row.svelte';
	import SettingsCard from '#lib/components/settings-card.svelte';
	import { Button } from '@pocket-id/ui/button';
	import * as Field from '@pocket-id/ui/field';
	import { Switch } from '@pocket-id/ui/switch';
	import { cn } from '@pocket-id/ui/utils';
	import { m } from '#lib/paraglide/messages.js';
	import appConfigStore from '#lib/stores/application-configuration-store.ts';
	import type { AllAppConfig } from '#lib/types/application-configuration.type.ts';
	import { createForm, pickSchemaValues } from '#lib/utils/form-util.ts';
	import { trackFormChanges } from '#lib/utils/unsaved-changes-util.svelte.ts';
	import ChevronDownIcon from '~icons/solar/alt-arrow-down-bold';
	import SparklesIcon from '~icons/solar/stars-minimalistic-bold-duotone';
	import { mode } from 'mode-watcher';
	import { slide } from 'svelte/transition';
	import { z } from 'zod/v4';

	let {
		callback,
		appConfig,
		envOverrides
	}: {
		appConfig: AllAppConfig;
		envOverrides: Set<keyof AllAppConfig>;
		callback: (appConfig: Partial<AllAppConfig>) => Promise<void>;
	} = $props();

	const themeEnum = z.enum(THEME_NAMES as unknown as [string, ...string[]]);

	// Ranges match validateDynamicBackground in backend/internal/appconfig/service.go
	const formSchema = z.object({
		dynamicBackgroundEnabled: z.boolean(),
		dynamicBackgroundTheme: themeEnum,
		dynamicBackgroundDensity: z.number().min(0.0001).max(0.2),
		dynamicBackgroundFlowSpeed: z.number().min(0.01).max(10),
		dynamicBackgroundNoiseScale: z.number().min(0.0001).max(0.05),
		dynamicBackgroundTurbulence: z.number().int().min(1).max(30),
		dynamicBackgroundTrailFade: z.number().min(0.005).max(0.9),
		dynamicBackgroundParticleSize: z.number().min(0.5).max(1000)
	});

	const formStore = createForm(formSchema, pickSchemaValues(formSchema, appConfig));
	const inputs = formStore.inputs;

	// Saves through the page-wide unsaved-changes bar, like upstream's forms
	trackFormChanges(() => formStore, callback);

	// Live preview from the form state; the seed is random per mount, as on the sign-in page
	const previewSeed = Math.floor(Math.random() * 4294967295) + 1;

	// Debounced density so dragging the slider through high values doesn't thrash the worker
	let debouncedDensity = $state(appConfig.dynamicBackgroundDensity);
	$effect(() => {
		const d = $inputs.dynamicBackgroundDensity.value;
		const timer = setTimeout(() => (debouncedDensity = d), 100);
		return () => clearTimeout(timer);
	});

	const preview = $derived<DynamicBackgroundConfig>({
		theme: $inputs.dynamicBackgroundTheme.value,
		seed: previewSeed,
		density: debouncedDensity,
		flowSpeed: $inputs.dynamicBackgroundFlowSpeed.value,
		noiseScale: $inputs.dynamicBackgroundNoiseScale.value,
		turbulence: $inputs.dynamicBackgroundTurbulence.value,
		trailFade: $inputs.dynamicBackgroundTrailFade.value,
		particleSize: $inputs.dynamicBackgroundParticleSize.value
	});

	const currentMode = $derived<ColorMode>(mode.current ?? 'dark');

	let customizeOpen = $state(false);

	function resetDefaults() {
		$inputs.dynamicBackgroundTheme.value = DEFAULT_CONFIG.theme;
		$inputs.dynamicBackgroundDensity.value = DEFAULT_CONFIG.density;
		$inputs.dynamicBackgroundFlowSpeed.value = DEFAULT_CONFIG.flowSpeed;
		$inputs.dynamicBackgroundNoiseScale.value = DEFAULT_CONFIG.noiseScale;
		$inputs.dynamicBackgroundTurbulence.value = DEFAULT_CONFIG.turbulence;
		$inputs.dynamicBackgroundTrailFade.value = DEFAULT_CONFIG.trailFade;
		$inputs.dynamicBackgroundParticleSize.value = DEFAULT_CONFIG.particleSize;
	}

	const sliders = [
		{
			key: 'dynamicBackgroundDensity',
			label: m.particle_density(),
			min: 0.0001,
			max: 0.2,
			step: 0.0001
		},
		{ key: 'dynamicBackgroundFlowSpeed', label: m.flow_speed(), min: 0.01, max: 10, step: 0.01 },
		{
			key: 'dynamicBackgroundNoiseScale',
			label: m.noise_scale(),
			min: 0.0001,
			max: 0.05,
			step: 0.0001
		},
		{ key: 'dynamicBackgroundTurbulence', label: m.turbulence(), min: 1, max: 30, step: 1 },
		{ key: 'dynamicBackgroundTrailFade', label: m.trail_fade(), min: 0.005, max: 0.9, step: 0.005 },
		{
			key: 'dynamicBackgroundParticleSize',
			label: m.particle_size(),
			min: 0.5,
			max: 1000,
			step: 0.5
		}
	] as const;
</script>

<fieldset class="flex min-w-0 flex-col gap-4" disabled={$appConfigStore.uiConfigDisabled}>
	<SettingsCard title={m.dynamic_background()} description={m.dynamic_background_description()}>
		<SettingRow
			title={m.enable_dynamic_background()}
			icon={SparklesIcon}
			envOverride={envOverrides.has('dynamicBackgroundEnabled')}
		>
			{#snippet control(props)}
				<Switch {...props} bind:checked={$inputs.dynamicBackgroundEnabled.value} />
			{/snippet}
		</SettingRow>

		<!-- Live preview, rendered in the admin's current color mode -->
		<div class="border-border relative h-56 w-full overflow-hidden rounded-lg border">
			<DynamicBackground config={preview} mode={currentMode} class="h-full w-full" />
		</div>

		<!-- Theme grid: each tile shows only the admin's current color mode -->
		<Field.Field>
			<Field.Label>{m.theme()}</Field.Label>
			<div class="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">
				{#each THEMES as t (t.name)}
					{@const active = $inputs.dynamicBackgroundTheme.value === t.name}
					{@const variant = t[currentMode]}
					{@const textClass = currentMode === 'dark' ? 'text-white' : 'text-black'}
					{@const dotBorder = currentMode === 'dark' ? 'border-white/40' : 'border-black/20'}
					<button
						type="button"
						onclick={() => ($inputs.dynamicBackgroundTheme.value = t.name)}
						class={cn(
							'relative flex h-20 flex-col justify-between overflow-hidden rounded-md border-2 p-2 text-xs font-medium transition-all',
							active
								? 'border-primary ring-primary/40 ring-2'
								: 'border-transparent hover:scale-[1.02]'
						)}
						style={`background-color: rgb(${variant.bg[0]},${variant.bg[1]},${variant.bg[2]});`}
					>
						<span class="self-center {textClass}">{t.name}</span>
						<div class="flex justify-center gap-1">
							{#each variant.palette as c, i (i)}
								<span
									class="h-2 w-2 rounded-full border {dotBorder}"
									style={`background-color: rgb(${c[0]},${c[1]},${c[2]})`}
								></span>
							{/each}
						</div>
					</button>
				{/each}
			</div>
			{#if $inputs.dynamicBackgroundTheme.error}
				<Field.Error>{$inputs.dynamicBackgroundTheme.error}</Field.Error>
			{/if}
		</Field.Field>

		<!-- Customize pattern disclosure: tunable parameters -->
		<div class="border-border overflow-hidden rounded-lg border">
			<button
				type="button"
				class="hover:bg-muted/50 flex w-full items-center justify-between px-4 py-3 text-left text-sm font-medium transition-colors"
				onclick={() => (customizeOpen = !customizeOpen)}
				aria-expanded={customizeOpen}
			>
				<span>{m.customize_pattern()}</span>
				<ChevronDownIcon
					class={cn(
						'text-muted-foreground size-4 transition-transform duration-200',
						customizeOpen && 'rotate-180'
					)}
				/>
			</button>
			{#if customizeOpen}
				<div transition:slide={{ duration: 200 }}>
					<div class="grid grid-cols-1 gap-5 p-4 pt-2 md:grid-cols-2">
						{#each sliders as s (s.key)}
							<Field.Field>
								<Field.Label>
									{s.label}
									<span class="text-muted-foreground ml-2 font-mono text-xs">
										{$inputs[s.key].value}
									</span>
								</Field.Label>
								<input
									type="range"
									min={s.min}
									max={s.max}
									step={s.step}
									class="accent-primary w-full"
									bind:value={$inputs[s.key].value}
								/>
								{#if $inputs[s.key].error}
									<Field.Error>{$inputs[s.key].error}</Field.Error>
								{/if}
							</Field.Field>
						{/each}
					</div>
				</div>
			{/if}
		</div>

		<div>
			<Button type="button" variant="outline" onclick={resetDefaults}>
				{m.reset_to_defaults()}
			</Button>
		</div>
	</SettingsCard>
</fieldset>
