const number = (id, label, value, min, max, step, unit = '') =>
  ({ id, label, type: 'number', value, min, max, step, unit });
const toggle = (id, label, value) => ({ id, label, type: 'boolean', value });
const select = (id, label, value, options) => ({ id, label, type: 'enum', value, options });
const action = (id, label) => ({ id, label, type: 'action' });

const tabs = [
  { id: 'vehicle', title: 'Машина', groups: [
    ['Автомобиль', [
      select('model', 'Модель', 'Снежок', ['Roadster', 'Cybertruck', 'УАЗ', 'Снежок']),
      number('mass', 'Масса машины', 1480, 400, 5000, 10, 'кг'),
      number('power', 'Мощность двигателя', 110, 30, 600, 1, 'кВт'),
      number('grip', 'Сцепление шин', 1, .2, 2.5, .01, '×'),
    ]],
    ['Подвеска и руль', [
      number('spring', 'Жёсткость пружин', 32, 8, 100, 1, 'кН/м'),
      number('damper', 'Демпфирование', 4.5, .5, 15, .1, 'кН·с/м'),
      number('travel', 'Ход подвески', .24, .08, .55, .01, 'м'),
      number('steerAngle', 'Угол поворота колёс', 34, 10, 55, 1, '°'),
      number('steerRate', 'Скорость руля', 140, 30, 380, 5, '°/с'),
    ]],
  ] },
  { id: 'mode', title: 'Режим', groups: [
    ['Правила рейса', [
      toggle('flight', 'Полёт', false),
      toggle('flightCargo', 'Груз в полёте', true),
      toggle('cargoImmortal', 'Бессмертие груза', false),
      toggle('autoCatch', 'Пиппо ловит сам', false),
    ]],
  ] },
  { id: 'map', title: 'Карта', groups: [
    ['Маршрут', [
      select('level', 'Карта', 'Местиа', ['Местиа', 'Альпы', 'Майами', 'Полигон']),
      select('waypoint', 'Веха Местии', 'Старт', ['Старт', 'Поле', 'Брод', 'Арка', 'Башня']),
      action('teleport', 'Телепорт к вехе'),
    ]],
    ['Условия', [
      number('hour', 'Время суток', 16, 0, 23.75, .25, 'ч'),
      select('weather', 'Погода', 'Ясно', ['Ясно', 'Облачно', 'Дождь', 'Туман', 'Снег']),
      number('weatherStrength', 'Интенсивность погоды', .5, 0, 1, .01, '×'),
    ]],
  ] },
  { id: 'cargo', title: 'Груз', groups: [
    ['Комплект и стяжка', [
      select('cargoSet', 'Набор груза', 'Переезд', ['Пусто', 'Переезд', 'Хрупкий', 'Тяжёлый']),
      number('cargoMass', 'Множитель массы', 1, .1, 5, .05, '×'),
      select('tie', 'Крепление', 'Ремни', ['Свободно', 'Ремни', 'Жёстко']),
      number('tieStrength', 'Прочность стяжки', 1, 0, 3, .05, '×'),
    ]],
  ] },
  { id: 'effects', title: 'Эффекты', groups: [
    ['Колёса и частицы', [
      toggle('dust', 'Пыль', true),
      number('dustRate', 'Плотность пыли', 1, 0, 2, .05, '×'),
      toggle('tracks', 'Следы шин', true),
      number('trackLife', 'Время жизни следов', 14, 1, 60, 1, 'с'),
      toggle('splashes', 'Брызги', true),
      number('splashRate', 'Плотность брызг', 1, 0, 2, .05, '×'),
      toggle('particles', 'Частицы', true),
      number('particleBudget', 'Лимит частиц', 256, 0, 2048, 16, 'шт.'),
    ]],
  ] },
  { id: 'shader', title: 'Шейдеры', groups: [
    ['Грязь', [
      number('mudWetness', 'Влажность грязи', .45, 0, 1, .01, '×'),
      number('mudRoughness', 'Шероховатость грязи', .65, .05, 1, .01, '×'),
      number('mudDetail', 'Масштаб рисунка грязи', 1, .25, 4, .05, '×'),
    ]],
    ['Вода', [
      number('waterOpacity', 'Непрозрачность воды', .6, 0, 1, .01, '×'),
      number('waterWave', 'Высота волн', .14, 0, .8, .01, 'м'),
      number('waterFoam', 'Интенсивность пены', .5, 0, 1, .01, '×'),
      number('waterFlow', 'Скорость рисунка течения', 1, 0, 4, .05, '×'),
    ]],
    ['Трава', [
      number('grassWind', 'Амплитуда ветра', .35, 0, 1, .01, '×'),
      number('grassBend', 'Примятие травы', .5, 0, 1, .01, '×'),
      number('grassTint', 'Интенсивность тона травы', 1, 0, 2, .05, '×'),
    ]],
  ] },
  { id: 'color', title: 'Цвет', groups: [
    ['Свет и тон', [
      number('exposure', 'Экспозиция', 0, -2, 2, .05, 'EV'),
      number('contrast', 'Контраст', 100, 50, 160, 1, '%'),
      number('saturation', 'Насыщенность', 100, 0, 160, 1, '%'),
      number('temperature', 'Температура', 0, -100, 100, 1, ''),
    ]],
    ['Тональный диапазон', [
      number('shadows', 'Тени', 0, -100, 100, 1, ''),
      number('highlights', 'Света', 0, -100, 100, 1, ''),
      select('lut', 'LUT', 'Выкл.', ['Выкл.', 'Тёплый закат', 'Холодные тени', 'Монохром']),
    ]],
    ['Оптика', [
      number('vignette', 'Виньетка', 0, 0, 100, 1, '%'),
      number('grain', 'Зерно', 0, 0, 100, 1, '%'),
    ]],
  ] },
  { id: 'camera', title: 'Камера', groups: [
    ['Кадр', [
      number('fov', 'Поле зрения', 65, 35, 110, 1, '°'),
      number('distance', 'Дистанция камеры', 7, 2, 20, .1, 'м'),
      number('height', 'Высота камеры', 3.2, .5, 12, .1, 'м'),
      number('shake', 'Тряска камеры', 1, 0, 2, .05, '×'),
    ]],
  ] },
  { id: 'debug', title: 'Отладка', groups: [
    ['Диагностика', [
      toggle('fps', 'Счётчик FPS', false),
      toggle('colliders', 'Коллайдеры', false),
      number('timeScale', 'Скорость времени', 1, .1, 1, .05, '×'),
    ]],
    ['Сессия', [
      action('restart', 'Перезапустить уровень'),
      action('resetAll', 'Сбросить параметры'),
    ]],
  ] },
];

const colorPreset = {
  exposure: -.25, contrast: 119, saturation: 116, temperature: 24,
  shadows: -8, highlights: 12, lut: 'Тёплый закат', vignette: 30, grain: 12,
};
