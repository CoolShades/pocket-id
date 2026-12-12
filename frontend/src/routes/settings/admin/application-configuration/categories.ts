export const categories = [
	'general',
	'features',
	'signup',
	'signin',
	'email',
	'ldap',
	'oidc',
	'appearance',
	// Fork: dynamic background
	'dynamic-background'
] as const;

export type Category = (typeof categories)[number];
