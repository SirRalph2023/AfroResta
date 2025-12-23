import { Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { EventEmitter2 } from '@nestjs/event-emitter';
import { Cron, CronExpression } from '@nestjs/schedule';
import { AiAlert } from './entities/ai-alert.entity';
import { Order } from '../orders/entities/order.entity';
import { StockMovement } from '../stock/entities/stock-movement.entity';
import { VoidTransaction } from '../orders/entities/void-transaction.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { VideoAnalyticsService } from './video-analytics.service';
import { AnomalyDetectionService } from './anomaly-detection.service';

export interface AnomalyCheck {
  type: string;
  severity: 'info' | 'warning' | 'critical' | 'emergency';
  detected: boolean;
  confidence: number;
  description: string;
  metadata?: any;
}

@Injectable()
export class AiSupervisorService {
  private readonly logger = new Logger(AiSupervisorService.name);

  constructor(
    @InjectRepository(AiAlert)
    private aiAlertRepository: Repository<AiAlert>,
    @InjectRepository(Order)
    private orderRepository: Repository<Order>,
    @InjectRepository(StockMovement)
    private stockMovementRepository: Repository<StockMovement>,
    @InjectRepository(VoidTransaction)
    private voidRepository: Repository<VoidTransaction>,
    private eventEmitter: EventEmitter2,
    private notificationsService: NotificationsService,
    private videoAnalyticsService: VideoAnalyticsService,
    private anomalyDetectionService: AnomalyDetectionService,
  ) {}

  /**
   * Main AI Supervisor - Runs every 2 minutes
   * Checks for anomalies across all restaurant operations
   */
  @Cron(CronExpression.EVERY_2_MINUTES)
  async runSupervisorChecks() {
    this.logger.log('🤖 AI Supervisor running checks...');

    try {
      const activeRestaurants = await this.getActiveRestaurants();

      for (const restaurant of activeRestaurants) {
        await this.checkRestaurantOperations(restaurant.id);
      }

      this.logger.log('✅ AI Supervisor checks completed');
    } catch (error) {
      this.logger.error('❌ AI Supervisor check failed:', error);
    }
  }

  /**
   * Comprehensive restaurant operation checks
   */
  async checkRestaurantOperations(restaurantId: string): Promise<void> {
    const checks: AnomalyCheck[] = [];

    // 1. Theft & Fraud Detection
    checks.push(await this.detectUnusualVoids(restaurantId));
    checks.push(await this.detectCashShortages(restaurantId));
    checks.push(await this.detectStockTheft(restaurantId));
    checks.push(await this.detectUnauthorizedDiscounts(restaurantId));

    // 2. Service Quality Monitoring
    checks.push(await this.detectCustomerWaitingTooLong(restaurantId));
    checks.push(await this.detectKitchenDelays(restaurantId));
    checks.push(await this.detectUnhappyCustomers(restaurantId));

    // 3. Operational Efficiency
    checks.push(await this.detectStaffIdleTime(restaurantId));
    checks.push(await this.detectLowTableTurnover(restaurantId));

    // 4. Compliance & Safety
    checks.push(await this.detectTemperatureViolations(restaurantId));
    checks.push(await this.detectUnauthorizedAccess(restaurantId));

    // 5. Predictive Alerts
    checks.push(await this.predictStockShortage(restaurantId));
    checks.push(await this.predictCashShortage(restaurantId));

    // Process all anomalies
    for (const check of checks) {
      if (check.detected) {
        await this.handleAnomaly(restaurantId, check);
      }
    }
  }

  /**
   * THEFT DETECTION: Unusual void patterns
   * Flags: Multiple voids by same user, high-value voids, voids without reason
   */
  private async detectUnusualVoids(
    restaurantId: string,
  ): Promise<AnomalyCheck> {
    const last30Minutes = new Date(Date.now() - 30 * 60 * 1000);

    const recentVoids = await this.voidRepository.find({
      where: {
        restaurantId,
        voidedAt: last30Minutes,
      },
      relations: ['voidedBy'],
    });

    // Check for suspicious patterns
    const voidsByUser = new Map<string, number>();
    let totalVoidAmount = 0;
    let voidsWithoutReason = 0;

    for (const voidTx of recentVoids) {
      const count = voidsByUser.get(voidTx.voidedBy.id) || 0;
      voidsByUser.set(voidTx.voidedBy.id, count + 1);
      totalVoidAmount += Number(voidTx.amount);

      if (!voidTx.detailedExplanation || voidTx.detailedExplanation.length < 10) {
        voidsWithoutReason++;
      }
    }

    // Detection logic
    const maxVoidsPerUser = 3;
    const maxVoidAmount = 1000; // Currency threshold
    const suspiciousUser = Array.from(voidsByUser.entries()).find(
      ([_, count]) => count > maxVoidsPerUser,
    );

    if (suspiciousUser || totalVoidAmount > maxVoidAmount || voidsWithoutReason > 2) {
      return {
        type: 'unusual-void',
        severity: 'critical',
        detected: true,
        confidence: 85,
        description: `Suspicious void activity detected: ${recentVoids.length} voids in 30 mins, total value: ${totalVoidAmount}`,
        metadata: {
          voidCount: recentVoids.length,
          totalAmount: totalVoidAmount,
          suspiciousUserId: suspiciousUser?.[0],
          voidsWithoutReason,
        },
      };
    }

    return { type: 'unusual-void', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * THEFT DETECTION: Cash register shortages
   */
  private async detectCashShortages(
    restaurantId: string,
  ): Promise<AnomalyCheck> {
    // Get today's cash payments
    const today = new Date();
    today.setHours(0, 0, 0, 0);

    const cashOrders = await this.orderRepository
      .createQueryBuilder('order')
      .leftJoinAndSelect('order.payments', 'payment')
      .where('order.restaurantId = :restaurantId', { restaurantId })
      .andWhere('order.createdAt >= :today', { today })
      .andWhere('payment.method = :method', { method: 'cash' })
      .getMany();

    const expectedCash = cashOrders.reduce(
      (sum, order) => sum + Number(order.totalAmount),
      0,
    );

    // This would compare with actual physical cash count (from POS terminal)
    // For now, we'll flag if there's a large volume of cash transactions
    // In production, integrate with cash drawer sensors

    const variance = 0; // Placeholder - would come from actual cash count
    const variancePercentage = (variance / expectedCash) * 100;

    if (Math.abs(variancePercentage) > 5) {
      return {
        type: 'cash-shortage',
        severity: 'critical',
        detected: true,
        confidence: 90,
        description: `Cash variance detected: ${variancePercentage.toFixed(2)}% (${variance})`,
        metadata: { expected: expectedCash, actual: expectedCash + variance, variance },
      };
    }

    return { type: 'cash-shortage', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * THEFT DETECTION: Stock disappearing without corresponding sales
   */
  private async detectStockTheft(restaurantId: string): Promise<AnomalyCheck> {
    const last24Hours = new Date(Date.now() - 24 * 60 * 60 * 1000);

    const movements = await this.stockMovementRepository.find({
      where: {
        restaurantId,
        timestamp: last24Hours,
        movementType: 'waste', // Suspicious if too much waste
      },
    });

    const totalWasteValue = movements.reduce(
      (sum, movement) => sum + Number(movement.totalCost || 0),
      0,
    );

    const wasteThreshold = 500; // Currency threshold for waste

    if (totalWasteValue > wasteThreshold) {
      return {
        type: 'stock-theft',
        severity: 'warning',
        detected: true,
        confidence: 70,
        description: `Unusually high stock waste: ${totalWasteValue} in 24 hours`,
        metadata: { wasteValue: totalWasteValue, itemCount: movements.length },
      };
    }

    return { type: 'stock-theft', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * SERVICE QUALITY: Customers waiting too long
   */
  private async detectCustomerWaitingTooLong(
    restaurantId: string,
  ): Promise<AnomalyCheck> {
    const pendingOrders = await this.orderRepository.find({
      where: {
        restaurantId,
        status: 'pending',
      },
    });

    const longWaitOrders = pendingOrders.filter((order) => {
      const waitTime = Date.now() - order.createdAt.getTime();
      const waitMinutes = waitTime / (1000 * 60);
      return waitMinutes > 15; // 15 minutes threshold
    });

    if (longWaitOrders.length > 0) {
      return {
        type: 'customer-waiting',
        severity: 'warning',
        detected: true,
        confidence: 95,
        description: `${longWaitOrders.length} orders waiting >15 minutes`,
        metadata: { 
          orderIds: longWaitOrders.map(o => o.id),
          maxWaitMinutes: Math.max(...longWaitOrders.map(o => 
            (Date.now() - o.createdAt.getTime()) / (1000 * 60)
          ))
        },
      };
    }

    return { type: 'customer-waiting', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * SERVICE QUALITY: Kitchen delays
   */
  private async detectKitchenDelays(
    restaurantId: string,
  ): Promise<AnomalyCheck> {
    const preparingOrders = await this.orderRepository.find({
      where: {
        restaurantId,
        status: 'preparing',
      },
      relations: ['orderItems'],
    });

    const delayedOrders = preparingOrders.filter((order) => {
      const cookingTime = Date.now() - order.createdAt.getTime();
      const cookingMinutes = cookingTime / (1000 * 60);
      return cookingMinutes > 30; // 30 minutes threshold
    });

    if (delayedOrders.length > 0) {
      return {
        type: 'kitchen-delay',
        severity: 'critical',
        detected: true,
        confidence: 92,
        description: `${delayedOrders.length} orders delayed in kitchen >30 minutes`,
        metadata: { orderIds: delayedOrders.map(o => o.id) },
      };
    }

    return { type: 'kitchen-delay', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * AI VIDEO ANALYTICS: Detect unhappy customers via facial recognition
   */
  private async detectUnhappyCustomers(
    restaurantId: string,
  ): Promise<AnomalyCheck> {
    const sentiments = await this.videoAnalyticsService.getRecentSentiments(
      restaurantId,
      5, // Last 5 minutes
    );

    const unhappyCount = sentiments.filter(
      (s) => s.sentiment === 'unhappy' || s.sentiment === 'angry',
    ).length;

    if (unhappyCount > 2) {
      return {
        type: 'customer-unhappy',
        severity: 'warning',
        detected: true,
        confidence: 78,
        description: `${unhappyCount} unhappy customers detected via facial analysis`,
        metadata: { unhappyCount, totalScanned: sentiments.length },
      };
    }

    return { type: 'customer-unhappy', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * PREDICTIVE: Stock will run out soon
   */
  private async predictStockShortage(
    restaurantId: string,
  ): Promise<AnomalyCheck> {
    const prediction = await this.anomalyDetectionService.predictStockRunout(
      restaurantId,
    );

    if (prediction.criticalItems.length > 0) {
      return {
        type: 'stock-shortage-predicted',
        severity: 'warning',
        detected: true,
        confidence: prediction.confidence,
        description: `${prediction.criticalItems.length} items predicted to run out soon`,
        metadata: { items: prediction.criticalItems },
      };
    }

    return { type: 'stock-shortage-predicted', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  // Placeholder methods for other checks
  private async detectUnauthorizedDiscounts(restaurantId: string): Promise<AnomalyCheck> {
    return { type: 'unauthorized-discount', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  private async detectStaffIdleTime(restaurantId: string): Promise<AnomalyCheck> {
    return { type: 'staff-idle', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  private async detectLowTableTurnover(restaurantId: string): Promise<AnomalyCheck> {
    return { type: 'low-turnover', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  private async detectTemperatureViolations(restaurantId: string): Promise<AnomalyCheck> {
    return { type: 'temperature-alert', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  private async detectUnauthorizedAccess(restaurantId: string): Promise<AnomalyCheck> {
    return { type: 'unauthorized-access', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  private async predictCashShortage(restaurantId: string): Promise<AnomalyCheck> {
    return { type: 'cash-shortage-predicted', severity: 'info', detected: false, confidence: 0, description: '' };
  }

  /**
   * Handle detected anomaly - Create alert and notify owner
   */
  private async handleAnomaly(
    restaurantId: string,
    check: AnomalyCheck,
  ): Promise<void> {
    // Create AI alert
    const alert = this.aiAlertRepository.create({
      restaurantId,
      alertType: check.type,
      severity: check.severity,
      title: this.getAlertTitle(check.type),
      description: check.description,
      aiConfidence: check.confidence,
      status: 'active',
      metadata: check.metadata,
    });

    await this.aiAlertRepository.save(alert);

    // Emit event for real-time dashboard
    this.eventEmitter.emit('ai.alert.created', {
      restaurantId,
      alert,
    });

    // Send notification to owner
    if (check.severity === 'critical' || check.severity === 'emergency') {
      await this.notificationsService.sendOwnerAlert(restaurantId, alert);
    }

    this.logger.warn(
      `🚨 Anomaly detected in restaurant ${restaurantId}: ${check.description}`,
    );
  }

  private getAlertTitle(type: string): string {
    const titles = {
      'unusual-void': '⚠️ Suspicious Void Activity',
      'cash-shortage': '💰 Cash Register Shortage',
      'stock-theft': '📦 Unusual Stock Movement',
      'customer-waiting': '⏰ Customers Waiting Too Long',
      'kitchen-delay': '🍳 Kitchen Delays Detected',
      'customer-unhappy': '😞 Unhappy Customers Detected',
      'stock-shortage-predicted': '📉 Stock Shortage Predicted',
    };
    return titles[type] || 'Alert';
  }

  private async getActiveRestaurants(): Promise<any[]> {
    // Placeholder - would query restaurants table
    return [];
  }
}
