'use client';

import { useEffect, useState } from 'react';
import { io, Socket } from 'socket.io-client';
import { 
  ChartBarIcon, 
  VideoCameraIcon, 
  BellAlertIcon,
  UsersIcon,
  CurrencyDollarIcon,
  ShoppingCartIcon,
  ClockIcon,
  ExclamationTriangleIcon 
} from '@heroicons/react/24/outline';
import { motion } from 'framer-motion';
import toast from 'react-hot-toast';

interface DashboardMetrics {
  todayRevenue: number;
  yesterdayRevenue: number;
  activeStaff: number;
  activeOrders: number;
  averageOrderValue: number;
  tableOccupancy: number;
  criticalAlerts: number;
  customerSatisfaction: number;
}

interface Alert {
  id: string;
  severity: 'info' | 'warning' | 'critical' | 'emergency';
  title: string;
  description: string;
  timestamp: string;
}

interface LiveCamera {
  id: string;
  name: string;
  location: string;
  streamUrl: string;
  isOnline: boolean;
}

export default function OwnerCommandCenter() {
  const [socket, setSocket] = useState<Socket | null>(null);
  const [metrics, setMetrics] = useState<DashboardMetrics>({
    todayRevenue: 0,
    yesterdayRevenue: 0,
    activeStaff: 0,
    activeOrders: 0,
    averageOrderValue: 0,
    tableOccupancy: 0,
    criticalAlerts: 0,
    customerSatisfaction: 0,
  });
  const [alerts, setAlerts] = useState<Alert[]>([]);
  const [cameras, setCameras] = useState<LiveCamera[]>([]);
  const [selectedView, setSelectedView] = useState<'overview' | 'cameras' | 'alerts' | 'staff'>('overview');

  // Initialize WebSocket connection
  useEffect(() => {
    const socketInstance = io(process.env.NEXT_PUBLIC_API_URL || 'http://localhost:3000', {
      auth: {
        token: localStorage.getItem('token'),
      },
    });

    setSocket(socketInstance);

    // Listen for real-time updates
    socketInstance.on('metrics:update', (data: DashboardMetrics) => {
      setMetrics(data);
    });

    socketInstance.on('alert:new', (alert: Alert) => {
      setAlerts(prev => [alert, ...prev].slice(0, 20));
      
      if (alert.severity === 'critical' || alert.severity === 'emergency') {
        toast.error(alert.title, {
          icon: '🚨',
          duration: 10000,
        });
        
        // Play alert sound
        const audio = new Audio('/sounds/alert.mp3');
        audio.play().catch(() => {});
      }
    });

    socketInstance.on('cameras:update', (cameraList: LiveCamera[]) => {
      setCameras(cameraList);
    });

    return () => {
      socketInstance.disconnect();
    };
  }, []);

  const MetricCard = ({ title, value, change, icon: Icon, color }: any) => (
    <motion.div
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      className={`bg-white rounded-xl shadow-lg p-6 border-l-4 ${color}`}
    >
      <div className="flex items-center justify-between">
        <div>
          <p className="text-gray-500 text-sm font-medium">{title}</p>
          <h3 className="text-3xl font-bold mt-2">{value}</h3>
          {change && (
            <p className={`text-sm mt-1 ${change >= 0 ? 'text-green-600' : 'text-red-600'}`}>
              {change >= 0 ? '↑' : '↓'} {Math.abs(change)}% vs yesterday
            </p>
          )}
        </div>
        <div className={`p-4 rounded-full ${color.replace('border', 'bg')} bg-opacity-10`}>
          <Icon className={`w-8 h-8 ${color.replace('border-', 'text-')}`} />
        </div>
      </div>
    </motion.div>
  );

  const AlertItem = ({ alert }: { alert: Alert }) => {
    const severityColors = {
      info: 'bg-blue-100 text-blue-800 border-blue-300',
      warning: 'bg-yellow-100 text-yellow-800 border-yellow-300',
      critical: 'bg-orange-100 text-orange-800 border-orange-300',
      emergency: 'bg-red-100 text-red-800 border-red-300',
    };

    return (
      <motion.div
        initial={{ opacity: 0, x: -20 }}
        animate={{ opacity: 1, x: 0 }}
        className={`p-4 rounded-lg border-l-4 mb-3 ${severityColors[alert.severity]}`}
      >
        <div className="flex items-start justify-between">
          <div>
            <h4 className="font-semibold">{alert.title}</h4>
            <p className="text-sm mt-1 opacity-80">{alert.description}</p>
            <p className="text-xs mt-2">{new Date(alert.timestamp).toLocaleTimeString()}</p>
          </div>
          <button className="px-3 py-1 text-sm rounded-md hover:bg-black hover:bg-opacity-10">
            View
          </button>
        </div>
      </motion.div>
    );
  };

  const CameraGrid = () => (
    <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
      {cameras.map((camera) => (
        <motion.div
          key={camera.id}
          initial={{ opacity: 0, scale: 0.9 }}
          animate={{ opacity: 1, scale: 1 }}
          className="bg-black rounded-lg overflow-hidden relative aspect-video"
        >
          <div className="absolute top-2 left-2 z-10 flex items-center gap-2">
            <span className={`w-2 h-2 rounded-full ${camera.isOnline ? 'bg-green-500' : 'bg-red-500'}`} />
            <span className="text-white text-xs font-medium bg-black bg-opacity-50 px-2 py-1 rounded">
              {camera.name}
            </span>
          </div>
          <div className="absolute bottom-2 left-2 right-2 z-10">
            <p className="text-white text-xs bg-black bg-opacity-50 px-2 py-1 rounded">
              {camera.location}
            </p>
          </div>
          {camera.isOnline ? (
            <video
              src={camera.streamUrl}
              autoPlay
              muted
              className="w-full h-full object-cover"
            />
          ) : (
            <div className="flex items-center justify-center w-full h-full text-gray-500">
              <VideoCameraIcon className="w-12 h-12" />
            </div>
          )}
        </motion.div>
      ))}
    </div>
  );

  const revenueChange = metrics.yesterdayRevenue
    ? ((metrics.todayRevenue - metrics.yesterdayRevenue) / metrics.yesterdayRevenue) * 100
    : 0;

  return (
    <div className="min-h-screen bg-gradient-to-br from-orange-50 to-purple-50">
      {/* Header */}
      <header className="bg-white shadow-md sticky top-0 z-50">
        <div className="max-w-[2000px] mx-auto px-6 py-4">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-4">
              <h1 className="text-2xl font-bold text-gray-900">🍽️ Ubuntu Resto</h1>
              <span className="text-sm text-gray-500">Owner Command Center</span>
            </div>
            
            <nav className="flex items-center gap-2">
              {['overview', 'cameras', 'alerts', 'staff'].map((view) => (
                <button
                  key={view}
                  onClick={() => setSelectedView(view as any)}
                  className={`px-4 py-2 rounded-lg font-medium transition-colors ${
                    selectedView === view
                      ? 'bg-orange-500 text-white'
                      : 'bg-gray-100 text-gray-700 hover:bg-gray-200'
                  }`}
                >
                  {view.charAt(0).toUpperCase() + view.slice(1)}
                </button>
              ))}
            </nav>

            <div className="flex items-center gap-4">
              <div className="relative">
                <BellAlertIcon className="w-6 h-6 text-gray-600" />
                {metrics.criticalAlerts > 0 && (
                  <span className="absolute -top-1 -right-1 w-5 h-5 bg-red-500 text-white text-xs flex items-center justify-center rounded-full">
                    {metrics.criticalAlerts}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2">
                <div className="w-10 h-10 rounded-full bg-gradient-to-r from-orange-400 to-purple-500" />
                <div className="text-sm">
                  <p className="font-medium">Owner</p>
                  <p className="text-gray-500 text-xs">Premium Plan</p>
                </div>
              </div>
            </div>
          </div>
        </div>
      </header>

      <main className="max-w-[2000px] mx-auto px-6 py-8">
        {/* Overview */}
        {selectedView === 'overview' && (
          <div className="space-y-6">
            {/* Metrics Grid */}
            <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6">
              <MetricCard
                title="Today's Revenue"
                value={`R ${metrics.todayRevenue.toLocaleString()}`}
                change={revenueChange}
                icon={CurrencyDollarIcon}
                color="border-green-500"
              />
              <MetricCard
                title="Active Orders"
                value={metrics.activeOrders}
                icon={ShoppingCartIcon}
                color="border-blue-500"
              />
              <MetricCard
                title="Active Staff"
                value={metrics.activeStaff}
                icon={UsersIcon}
                color="border-purple-500"
              />
              <MetricCard
                title="Table Occupancy"
                value={`${metrics.tableOccupancy}%`}
                icon={ClockIcon}
                color="border-orange-500"
              />
            </div>

            {/* Live Cameras Preview */}
            <div className="bg-white rounded-xl shadow-lg p-6">
              <div className="flex items-center justify-between mb-4">
                <h2 className="text-xl font-bold">📹 Live Cameras</h2>
                <button
                  onClick={() => setSelectedView('cameras')}
                  className="text-orange-600 hover:text-orange-700 text-sm font-medium"
                >
                  View All →
                </button>
              </div>
              <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
                {cameras.slice(0, 4).map((camera) => (
                  <div
                    key={camera.id}
                    className="bg-black rounded-lg overflow-hidden relative aspect-video cursor-pointer hover:ring-2 hover:ring-orange-500 transition"
                    onClick={() => setSelectedView('cameras')}
                  >
                    <span className={`absolute top-2 left-2 w-2 h-2 rounded-full z-10 ${camera.isOnline ? 'bg-green-500' : 'bg-red-500'}`} />
                    {camera.isOnline && <video src={camera.streamUrl} autoPlay muted className="w-full h-full object-cover" />}
                  </div>
                ))}
              </div>
            </div>

            {/* Recent Alerts */}
            <div className="bg-white rounded-xl shadow-lg p-6">
              <div className="flex items-center justify-between mb-4">
                <h2 className="text-xl font-bold">🚨 Recent Alerts</h2>
                <button
                  onClick={() => setSelectedView('alerts')}
                  className="text-orange-600 hover:text-orange-700 text-sm font-medium"
                >
                  View All →
                </button>
              </div>
              <div className="space-y-3">
                {alerts.slice(0, 5).map((alert) => (
                  <AlertItem key={alert.id} alert={alert} />
                ))}
                {alerts.length === 0 && (
                  <div className="text-center py-8 text-gray-500">
                    <ExclamationTriangleIcon className="w-12 h-12 mx-auto mb-2 opacity-50" />
                    <p>No alerts - All systems running smoothly! ✅</p>
                  </div>
                )}
              </div>
            </div>
          </div>
        )}

        {/* Full Camera View */}
        {selectedView === 'cameras' && (
          <div className="bg-white rounded-xl shadow-lg p-6">
            <h2 className="text-2xl font-bold mb-6">📹 Live Camera Feed</h2>
            <CameraGrid />
          </div>
        )}

        {/* Full Alerts View */}
        {selectedView === 'alerts' && (
          <div className="bg-white rounded-xl shadow-lg p-6">
            <h2 className="text-2xl font-bold mb-6">🚨 All Alerts</h2>
            <div className="space-y-3">
              {alerts.map((alert) => (
                <AlertItem key={alert.id} alert={alert} />
              ))}
            </div>
          </div>
        )}

        {/* Staff View */}
        {selectedView === 'staff' && (
          <div className="bg-white rounded-xl shadow-lg p-6">
            <h2 className="text-2xl font-bold mb-6">👥 Staff Monitor</h2>
            <p className="text-gray-500">Staff tracking coming soon...</p>
          </div>
        )}
      </main>
    </div>
  );
}
