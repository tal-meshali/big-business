/**
 * Guarded wrappers for the Founder (custom companies) RPCs, registered by
 * main.ts as a namespace import. Each is a named arrow for the reason given
 * in guarded_services.ts.
 */
import { guarded } from './input';
import { rpcFounderState, rpcReportCompanies, rpcSaveCompany, rpcSetCompaniesActive, rpcUploadCompanyLogo } from './rpc_founder';
import { rpcCompanyQueue, rpcModerateCompanies } from './rpc_founder_moderation';

function run(fn: nkruntime.RpcFunction, ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string | void {
  return guarded(fn, ctx, logger, nk, payload);
}

export const guardedFounderState: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcFounderState, ctx, logger, nk, payload);
export const guardedSaveCompany: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcSaveCompany, ctx, logger, nk, payload);
export const guardedUploadCompanyLogo: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcUploadCompanyLogo, ctx, logger, nk, payload);
export const guardedSetCompaniesActive: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcSetCompaniesActive, ctx, logger, nk, payload);
export const guardedReportCompanies: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcReportCompanies, ctx, logger, nk, payload);
export const guardedCompanyQueue: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcCompanyQueue, ctx, logger, nk, payload);
export const guardedModerateCompanies: nkruntime.RpcFunction = (ctx, logger, nk, payload) => run(rpcModerateCompanies, ctx, logger, nk, payload);
