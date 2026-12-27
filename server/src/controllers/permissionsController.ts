import { Request, Response } from 'express';
import { prisma } from '../config/database';
import { asyncHandler, CustomError } from '../middleware/errorHandler';

export const logPermission = asyncHandler(async (req: any, res: Response): Promise<void> => {
  const { deviceid, permission, status, error } = req.body as { deviceid?: string; permission: string; status: string; error?: string };
  if (typeof permission !== 'string' || typeof status !== 'string' || !permission || !status) {
    throw new CustomError('permission and status are required', 400);
  }
  // The owner is always the signed-in user, never a value from the request body.
  const userid = req.user.role ? null : req.user.id;
  const row = await prisma.permissionLog.create({ data: { userid, deviceid: deviceid || null, permission, status, error: error || null } });
  res.status(201).json({ success: true, message: 'Permission logged', data: { id: row.id } });
});

export const getPermissionStatus = asyncHandler(async (req: any, res: Response): Promise<void> => {
  const deviceid = (req.query.deviceid as string) || null;
  const permission = (req.query.permission as string) || null;

  const where: any = { userid: req.user.id };
  if (deviceid) where.deviceid = deviceid;
  if (permission) where.permission = permission;

  const latest = await prisma.permissionLog.findFirst({ where, orderBy: { createdAt: 'desc' }, select: { permission: true, status: true, error: true, createdAt: true } });
  res.status(200).json({ success: true, message: 'Permission status', data: latest || null });
});


