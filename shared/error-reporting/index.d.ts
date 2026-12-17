export function initErrorReporting(service: string): void;
export function reportError(error: unknown): string | undefined;
export function flushErrorReporting(timeout?: number): Promise<boolean>;
