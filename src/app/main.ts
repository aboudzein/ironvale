import { start } from './start.ts'
import { audio } from '../plugins/audio/index.ts'
import { checkpoints } from '../plugins/checkpoints/index.ts'
import { threats } from '../plugins/threats/index.ts'

void start([audio, checkpoints, threats])
